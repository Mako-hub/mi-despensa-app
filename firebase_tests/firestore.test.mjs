import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  arrayRemove, arrayUnion, collection, deleteDoc, deleteField, doc, getDoc,
  getDocs, increment, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import { contextOf, createEnv, emailOf, profile, seed, venue } from './helpers.mjs';

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const as = (uid, options) => contextOf(env, uid, options).firestore();
const R1 = 'restaurants/r1';

describe('perfil de usuario', () => {
  test('nadie puede darse rol de admin', async () => {
    for (const role of ['UserRole.admin', 'UserRole.globalManager']) {
      await assertFails(updateDoc(doc(as('outsider'), 'users/outsider'), { role }));
      await assertFails(setDoc(doc(as('nuevo'), 'users/nuevo'), profile('nuevo', { role })));
    }
  });

  test('nadie puede cambiar el rol ni los locales de otro usuario', async () => {
    const target = doc(as('outsider'), 'users/employee');
    await assertFails(updateDoc(target, { role: 'UserRole.admin' }));
    await assertFails(updateDoc(target, { assignedRestaurants: [] }));
  });

  test('cada uno lee solo su perfil', async () => {
    await assertSucceeds(getDoc(doc(as('viewer'), 'users/viewer')));
    await assertFails(getDoc(doc(as('outsider'), 'users/owner')));
    await assertFails(getDocs(collection(as('owner'), 'users')));
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'users/owner')));
  });

  test('un usuario sin verificar puede crear su perfil base', async () => {
    const db = as('nuevo', { verified: false });
    await assertSucceeds(setDoc(doc(db, 'users/nuevo'), profile('nuevo')));
  });

  test('no se puede declarar un email ajeno', async () => {
    await assertFails(setDoc(doc(as('nuevo'), 'users/nuevo'), profile('nuevo', { email: emailOf('owner') })));
    await assertFails(updateDoc(doc(as('viewer'), 'users/viewer'), { email: emailOf('owner') }));
  });

  test('acepta un correo escrito con mayúsculas', async () => {
    await assertSucceeds(setDoc(doc(as('nuevo'), 'users/nuevo'), profile('nuevo', { email: 'Nuevo@Test.com' })));
  });

  test('puede editar su nombre y su lista de locales', async () => {
    await assertSucceeds(updateDoc(doc(as('viewer'), 'users/viewer'),
      profile('viewer', { name: 'Ana', assignedRestaurants: ['r1', 'r3'] })));
  });
});

describe('acceso a locales', () => {
  test('un extraño no puede leer ni listar locales', async () => {
    await assertFails(getDoc(doc(as('outsider'), R1)));
    await assertFails(getDocs(collection(as('outsider'), 'restaurants')));
    await assertFails(getDocs(query(collection(as('outsider'), 'restaurants'), where('joinCode', '==', 'CODER1'))));
  });

  test('un miembro encuentra sus locales', async () => {
    await assertSucceeds(getDoc(doc(as('viewer'), R1)));
    await assertSucceeds(getDocs(query(collection(as('viewer'), 'restaurants'), where('assignedUsers', 'array-contains', 'viewer'))));
  });

  test('sin email verificado no hay acceso al local', async () => {
    const db = as('owner', { verified: false });
    await assertFails(getDoc(doc(db, R1)));
    await assertFails(getDoc(doc(db, `${R1}/inventoryItems/i1`)));
  });

  test('un extraño no puede hacerse dueño', async () => {
    const ref = doc(as('outsider'), R1);
    await assertFails(updateDoc(ref, { ownerId: 'outsider' }));
    await assertFails(updateDoc(ref, {
      assignedUsers: arrayUnion('outsider'), 'userRoles.outsider': 'UserRole.owner',
    }));
    await assertFails(updateDoc(ref, {
      assignedUsers: ['outsider'], userRoles: { outsider: 'UserRole.owner' },
    }));
  });

  test('un miembro no puede ascenderse', async () => {
    for (const uid of ['viewer', 'employee', 'manager']) {
      await assertFails(updateDoc(doc(as(uid), R1), { [`userRoles.${uid}`]: 'UserRole.owner' }));
    }
  });
});

describe('alta y baja de locales', () => {
  const create = (uid, data, code = data.joinCode) => {
    const db = as(uid);
    const batch = writeBatch(db);
    batch.set(doc(db, `restaurants/${data.id}`), data);
    batch.set(doc(db, `joinCodes/${code}`), { restaurantId: data.id });
    return batch.commit();
  };

  test('un usuario verificado crea su local con código y ubicaciones', async () => {
    await assertSucceeds(create('outsider', venue('r9', 'outsider')));
    await assertSucceeds(setDoc(doc(as('outsider'), 'restaurants/r9/locations/a'), { name: 'Bodega' }));
  });

  test('no se crea a nombre de otro ni con miembros agregados', async () => {
    await assertFails(create('outsider', venue('r9', 'owner')));
    await assertFails(create('outsider', venue('r9', 'outsider', { assignedUsers: ['outsider', 'owner'] })));
  });

  test('no se puede robar un código existente', async () => {
    await assertFails(create('outsider', venue('r9', 'outsider', { joinCode: 'CODER1' })));
    await assertFails(setDoc(doc(as('other'), 'joinCodes/CODER1'), { restaurantId: 'r2' }));
    await assertFails(deleteDoc(doc(as('other'), 'joinCodes/CODER1')));
  });

  test('el dueño puede borrar su local; el encargado no', async () => {
    const remove = (uid) => {
      const db = as(uid);
      const batch = writeBatch(db);
      batch.delete(doc(db, 'joinCodes/CODER1'));
      batch.delete(doc(db, R1));
      return batch.commit();
    };
    await assertFails(remove('manager'));
    await assertSucceeds(remove('owner'));
  });
});

describe('ingreso por código', () => {
  const join = (uid, code, { role = 'UserRole.viewer', proof = true } = {}) => {
    const db = as(uid);
    const batch = writeBatch(db);
    batch.update(doc(db, `users/${uid}`), {
      assignedRestaurants: arrayUnion('r1'),
      ...(proof ? { lastJoinCode: code } : {}),
    });
    batch.update(doc(db, R1), {
      assignedUsers: arrayUnion(uid), [`userRoles.${uid}`]: role,
    });
    batch.set(doc(db, `${R1}/members/${uid}`), { uid, name: uid, email: emailOf(uid) });
    return batch.commit();
  };

  test('los códigos se consultan de a uno, nunca en lista', async () => {
    await assertSucceeds(getDoc(doc(as('outsider'), 'joinCodes/CODER1')));
    await assertFails(getDocs(collection(as('outsider'), 'joinCodes')));
  });

  test('con el código correcto entra como observador', async () => {
    await assertSucceeds(join('outsider', 'CODER1'));
    await assertSucceeds(getDoc(doc(as('outsider'), R1)));
  });

  test('sin código o con código equivocado no entra', async () => {
    await assertFails(join('outsider', 'MALO99'));
    await assertFails(join('outsider', 'CODER1', { proof: false }));
  });

  test('no puede entrar con un rol mayor', async () => {
    await assertFails(join('outsider', 'CODER1', { role: 'UserRole.employee' }));
    await assertFails(join('outsider', 'CODER1', { role: 'UserRole.owner' }));
  });

  test('no puede tocar a otros miembros al entrar', async () => {
    const db = as('outsider');
    await updateDoc(doc(db, 'users/outsider'), { lastJoinCode: 'CODER1' });
    await assertFails(updateDoc(doc(db, R1), {
      assignedUsers: ['owner', 'outsider'], 'userRoles.outsider': 'UserRole.viewer',
    }));
    await assertFails(updateDoc(doc(db, R1), {
      assignedUsers: arrayUnion('outsider'),
      'userRoles.outsider': 'UserRole.viewer',
      'userRoles.viewer': 'UserRole.owner',
    }));
  });
});

describe('gestión de personal', () => {
  const revoke = (actor, uid) => {
    const db = as(actor);
    const batch = writeBatch(db);
    batch.update(doc(db, R1), {
      assignedUsers: arrayRemove(uid), [`userRoles.${uid}`]: deleteField(),
    });
    batch.delete(doc(db, `${R1}/members/${uid}`));
    return batch.commit();
  };

  test('el dueño cambia roles; el encargado no', async () => {
    const change = { 'userRoles.viewer': 'UserRole.employee' };
    await assertSucceeds(updateDoc(doc(as('owner'), R1), change));
    await assertFails(updateDoc(doc(as('manager'), R1), { 'userRoles.viewer': 'UserRole.viewer' }));
  });

  test('revocar corta el acceso de inmediato', async () => {
    await assertSucceeds(revoke('owner', 'employee'));
    await assertFails(getDoc(doc(as('employee'), R1)));
    await assertFails(getDoc(doc(as('employee'), `${R1}/inventoryItems/i1`)));
  });

  test('no se puede expulsar ni reemplazar al propietario', async () => {
    await updateDoc(doc(as('owner'), R1), { 'userRoles.manager': 'UserRole.owner' });
    await assertFails(revoke('manager', 'owner'));
    await assertFails(updateDoc(doc(as('manager'), R1), { ownerId: 'manager' }));
  });

  test('las fichas del equipo son visibles solo para el local', async () => {
    await assertSucceeds(getDocs(collection(as('owner'), `${R1}/members`)));
    await assertFails(getDocs(collection(as('outsider'), `${R1}/members`)));
  });

  test('cada miembro escribe solo su ficha y con su email', async () => {
    const card = (uid, email = emailOf(uid)) => ({ uid, name: uid, email });
    await assertSucceeds(setDoc(doc(as('viewer'), `${R1}/members/viewer`), card('viewer')));
    await assertFails(setDoc(doc(as('viewer'), `${R1}/members/manager`), card('manager')));
    await assertFails(setDoc(doc(as('viewer'), `${R1}/members/viewer`), card('viewer', emailOf('owner'))));
    await assertFails(setDoc(doc(as('outsider'), `${R1}/members/outsider`), card('outsider')));
    await assertFails(setDoc(doc(as('viewer'), `${R1}/members/viewer`), { ...card('viewer'), name: 5 }));
  });

  test('el dueño regenera el código', async () => {
    const regenerate = (uid, withDoc = true) => {
      const db = as(uid);
      const batch = writeBatch(db);
      batch.update(doc(db, R1), { joinCode: 'NUEVO123' });
      if (withDoc) batch.set(doc(db, 'joinCodes/NUEVO123'), { restaurantId: 'r1' });
      batch.delete(doc(db, 'joinCodes/CODER1'));
      return batch.commit();
    };
    await assertFails(regenerate('manager'));
    await assertFails(regenerate('owner', false));
    await assertSucceeds(regenerate('owner'));
  });

  test('si otro local ocupó el código, el dueño igual puede regenerarlo', async () => {
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), 'joinCodes/CODER1'), { restaurantId: 'r2' }));
    const db = as('owner');
    const batch = writeBatch(db);
    batch.update(doc(db, R1), { joinCode: 'NUEVO123' });
    batch.set(doc(db, 'joinCodes/NUEVO123'), { restaurantId: 'r1' });
    await assertSucceeds(batch.commit());
  });

  test('el dueño registra el código de un local anterior a joinCodes', async () => {
    await env.withSecurityRulesDisabled((ctx) => deleteDoc(doc(ctx.firestore(), 'joinCodes/CODER1')));
    const ref = (uid) => doc(as(uid), 'joinCodes/CODER1');
    await assertFails(setDoc(ref('other'), { restaurantId: 'r1' }));
    await assertSucceeds(setDoc(ref('owner'), { restaurantId: 'r1' }));
  });
});

describe('datos del local', () => {
  test('permisos por rol sobre el inventario', async () => {
    const item = (uid) => doc(as(uid), `${R1}/inventoryItems/i1`);
    await assertSucceeds(getDoc(item('viewer')));
    await assertFails(updateDoc(item('viewer'), { quantity: 1 }));
    await assertSucceeds(updateDoc(item('employee'), { quantity: 1 }));
    await assertFails(deleteDoc(item('employee')));
    await assertSucceeds(deleteDoc(item('manager')));
    await assertFails(getDoc(item('other')));
  });

  test('recetas y menús: leen los miembros, planifican dueño y encargado', async () => {
    for (const path of [`${R1}/recipes/x`, `${R1}/weeklyMenus/2026-12-21`]) {
      await assertSucceeds(setDoc(doc(as('manager'), path), { name: 'x' }));
      await assertSucceeds(getDoc(doc(as('viewer'), path)));
      await assertFails(setDoc(doc(as('employee'), path), { name: 'y' }));
      await assertFails(getDoc(doc(as('other'), path)));
    }
  });

  test('dos ajustes simultáneos con su historial se acumulan', async () => {
    const adjust = (uid, delta) => {
      const db = as(uid);
      const batch = writeBatch(db);
      batch.update(doc(db, `${R1}/inventoryItems/i1`), { quantity: increment(delta) });
      batch.set(doc(db, `activityLog/${uid}`), { restaurantId: 'r1', userId: uid });
      return batch.commit();
    };
    await assertSucceeds(Promise.all([adjust('employee', -2), adjust('manager', -1)]));
    const item = await getDoc(doc(as('viewer'), `${R1}/inventoryItems/i1`));
    assert.equal(item.data().quantity, 2);
  });

  test('el catálogo es propio de cada local', async () => {
    const product = (uid) => doc(as(uid), `${R1}/products/p1`);
    await assertSucceeds(getDoc(product('viewer')));
    await assertFails(getDoc(product('other')));
    await assertFails(setDoc(product('other'), { name: 'X' }));
    await assertFails(setDoc(product('employee'), { name: 'X' }));
    await assertSucceeds(setDoc(product('manager'), { name: 'Lomo fino' }));
  });

  test('el catálogo global anterior queda de solo lectura por id', async () => {
    const legacy = doc(as('manager'), 'products/legacy1');
    await assertSucceeds(getDoc(legacy));
    await assertFails(updateDoc(legacy, { name: 'X' }));
    await assertFails(getDocs(collection(as('manager'), 'products')));
  });

  test('el historial no se falsifica ni se modifica', async () => {
    const log = (uid, id, extra = {}) => setDoc(doc(as(uid), `activityLog/${id}`), {
      restaurantId: 'r1', userId: uid, eventType: 'STOCK_CHANGE', ...extra,
    });
    await assertSucceeds(log('employee', 'a'));
    await assertFails(log('employee', 'b', { userId: 'owner' }));
    await assertFails(log('employee', 'c', { restaurantId: null }));
    await assertFails(log('viewer', 'd'));
    await assertFails(updateDoc(doc(as('owner'), 'activityLog/a'), { eventType: 'X' }));
    await assertSucceeds(getDocs(query(collection(as('viewer'), 'activityLog'), where('restaurantId', '==', 'r1'))));
    await assertFails(getDocs(query(collection(as('other'), 'activityLog'), where('restaurantId', '==', 'r1'))));
  });

  test('un empleado registra temperatura y limpieza sin tocar el resto', async () => {
    await assertSucceeds(setDoc(doc(as('manager'), `${R1}/locations/fridge`), { name: 'Heladera', maxTempCelsius: 4 }));
    await assertSucceeds(setDoc(doc(as('manager'), `${R1}/cleaningTasks/floor`), { title: 'Pisos' }));
    const measure = (uid, id, extra = {}) => {
      const db = as(uid);
      return writeBatch(db)
        .set(doc(db, `${R1}/temperatureLogs/${id}`), { locationId: 'fridge', temperatureCelsius: 3 })
        .update(doc(db, `${R1}/locations/fridge`), { lastTempCelsius: 3, lastTempAt: new Date(), ...extra })
        .commit();
    };
    await assertSucceeds(measure('employee', 'a'));
    await assertFails(measure('employee', 'b', { maxTempCelsius: 20 }));
    await assertFails(measure('viewer', 'c'));
    const complete = (uid) => updateDoc(doc(as(uid), `${R1}/cleaningTasks/floor`), { lastCompletedAt: new Date(), lastCompletedBy: uid });
    await assertSucceeds(complete('employee'));
    await assertFails(complete('viewer'));
  });

  test('el admin global conserva el acceso', async () => {
    await assertSucceeds(getDoc(doc(as('admin'), R1)));
    await assertSucceeds(updateDoc(doc(as('admin'), 'users/viewer'), { role: 'UserRole.globalManager' }));
  });
});

describe('precios', () => {
  const COST = `${R1}/itemCosts/i1`;
  const LOG_COST = `${R1}/logCosts/log1`;
  const put = (path, data) => env.withSecurityRulesDisabled(
    (ctx) => setDoc(doc(ctx.firestore(), path), data));

  test('solo el dueño y el encargado leen los precios', async () => {
    await put(COST, { averageCostPrice: 3 });
    await put(LOG_COST, { estimatedLoss: 6 });
    for (const path of [COST, LOG_COST]) {
      for (const uid of ['owner', 'manager', 'admin']) {
        await assertSucceeds(getDoc(doc(as(uid), path)));
      }
      for (const uid of ['employee', 'viewer', 'other']) {
        await assertFails(getDoc(doc(as(uid), path)));
      }
    }
    await assertFails(getDocs(collection(as('employee'), `${R1}/itemCosts`)));
    await assertFails(getDocs(collection(as('employee'), `${R1}/logCosts`)));
  });

  test('un empleado no escribe precios y sí ajusta el stock', async () => {
    await assertFails(setDoc(doc(as('employee'), COST), { averageCostPrice: 1 }));
    await assertSucceeds(updateDoc(doc(as('employee'), `${R1}/inventoryItems/i1`), { quantity: 4 }));
    await assertSucceeds(setDoc(doc(as('manager'), COST), { averageCostPrice: 1 }));
  });

  test('los precios no vuelven a la ficha que lee todo el equipo', async () => {
    const item = `${R1}/inventoryItems/i1`;
    await assertFails(updateDoc(doc(as('owner'), item), { averageCostPrice: 9 }));
    await assertFails(setDoc(doc(as('owner'), `${R1}/inventoryItems/i2`), { averageCostPrice: 9 }));
    await put(item, { quantity: 5, averageCostPrice: 9 });
    await assertSucceeds(updateDoc(doc(as('employee'), item), { quantity: 3 }));
    await assertSucceeds(updateDoc(doc(as('owner'), item), { averageCostPrice: deleteField() }));
  });

  test('el historial del equipo no lleva costos', async () => {
    const log = (details) => ({ userId: 'employee', restaurantId: 'r1', details });
    const target = (id) => doc(as('employee'), `activityLog/${id}`);
    await assertFails(setDoc(target('a'), log({ quantity: 1, estimatedLoss: 5 })));
    await assertSucceeds(setDoc(target('b'), log({ quantity: 1 })));
  });
});
