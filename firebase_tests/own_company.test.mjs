import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  arrayRemove, deleteField, doc, getDoc, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';
import { company, contextOf, createEnv, seed } from './helpers.mjs';

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const as = (uid) => contextOf(env, uid).firestore();
const move = (uid, extra = {}) => ({
  companyId: 'eg',
  ownerId: '',
  assignedUsers: arrayRemove(uid),
  [`userRoles.${uid}`]: deleteField(),
  joinCode: deleteField(),
  ...extra,
});
const create = (uid, venues, extra) => {
  const db = as(uid);
  const batch = writeBatch(db).set(doc(db, 'companies/eg'), company('eg', uid));
  for (const id of venues) batch.update(doc(db, `restaurants/${id}`), move(uid, extra));
  return batch.commit();
};

test('el dueño crea su empresa con sus locales adentro', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), 'restaurants/r1'), { joinCode: 'VIEJO1' });
    // Un segundo local suyo, donde no figura en los roles.
    await setDoc(doc(ctx.firestore(), 'restaurants/r9'), {
      name: 'R9', ownerId: 'owner', assignedUsers: ['owner'], userRoles: {},
    });
  });
  await assertSucceeds(create('owner', ['r1', 'r9']));
  // Sigue mandando, ahora como ADMIN, y el equipo conserva su acceso.
  await assertSucceeds(updateDoc(doc(as('owner'), 'restaurants/r1'), { name: 'X' }));
  await assertSucceeds(getDoc(doc(as('employee'), 'restaurants/r1/inventoryItems/i1')));
  await assertFails(updateDoc(doc(as('employee'), 'restaurants/r1'), { name: 'Y' }));
});

test('nadie mete en su empresa un local que no es suyo', async () => {
  await assertFails(create('manager', ['r1']));
  await assertFails(create('owner', ['r1', 'r2']));
  // Ni saca uno de otra empresa, ni lo pone en una ajena.
  await assertFails(create('boss', ['v1']));
  await assertFails(updateDoc(doc(as('owner'), 'restaurants/r1'), move('owner', { companyId: 'c1' })));
});

test('al pasarlo no cambia al resto del equipo', async () => {
  await assertFails(create('owner', ['r1'], { 'userRoles.viewer': 'UserRole.restaurantManager' }));
  await assertFails(create('owner', ['r1'], { assignedUsers: ['manager'] }));
  await assertFails(create('owner', ['r1'], { name: 'Otro' }));
});
