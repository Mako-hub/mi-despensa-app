import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDocs, increment, setDoc, writeBatch,
} from 'firebase/firestore';
import { contextOf, createEnv, seed } from './helpers.mjs';

// "manager" es gerente en v1 y empleado en v2; "employee", empleado en los dos.
let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const as = (uid) => contextOf(env, uid).firestore();
const save = (uid, data = { name: 'Cocina' }, venueId = 'v1') =>
  setDoc(doc(as(uid), `restaurants/${venueId}/areas/a1`), data);

test('las áreas las cambia quien administra el local', async () => {
  await assertSucceeds(save('manager'));
  await assertSucceeds(save('boss', { name: 'Bar' }));
  await assertFails(save('employee'));
  await assertFails(save('manager', { name: 'Cocina' }, 'v2'));
  await assertFails(save('other'));
  await assertFails(deleteDoc(doc(as('employee'), 'restaurants/v1/areas/a1')));
  await assertSucceeds(deleteDoc(doc(as('manager'), 'restaurants/v1/areas/a1')));
});

test('solo guardan un nombre de largo razonable', async () => {
  for (const data of [{}, { name: '' }, { name: 5 }, { name: 'x'.repeat(61) },
    { name: 'Bar', extra: 1 }]) await assertFails(save('manager', data));
});

test('las ve el equipo del local y nadie más', async () => {
  const list = (uid) => getDocs(collection(as(uid), 'restaurants/v1/areas'));
  await assertSucceeds(list('employee'));
  await assertFails(list('other'));
});

const withdraw = (uid, details = {}) => {
  const db = as(uid);
  return writeBatch(db)
    .update(doc(db, 'restaurants/v1/inventoryItems/i1'), { quantity: increment(-1) })
    .set(doc(db, `activityLog/w-${uid}`), {
      eventType: 'AREA_WITHDRAWAL', userId: uid, restaurantId: 'v1', timestamp: new Date(),
      details: { areaId: 'a1', area: 'Cocina', quantity: 1, ...details },
    })
    .commit();
};

test('un empleado retira, pero sin dejar precios a la vista', async () => {
  await assertSucceeds(withdraw('employee'));
  await assertFails(withdraw('employee', { estimatedLoss: 3 }));
  await assertFails(withdraw('other'));
});
