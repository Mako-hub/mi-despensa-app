import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  arrayRemove, collection, deleteDoc, deleteField, doc, getDocs, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';
import { contextOf, createEnv, seed } from './helpers.mjs';

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(async () => {
  await seed(env);
  for (const [uid, venueId] of [['manager', 'v1'], ['employee', 'v2']]) {
    await assertSucceeds(setDoc(doc(as(uid), `companies/c1/staff/${uid}`), { venueId }));
  }
});

const as = (uid) => contextOf(env, uid).firestore();
const P1 = 'companies/c1/products/p1';
const product = { name: 'Plato', isArchived: false };
const list = (uid) => getDocs(collection(as(uid), 'companies/c1/products'));

test('el producto de un local lo ve toda la empresa y nadie más', async () => {
  await assertSucceeds(setDoc(doc(as('manager'), P1), product));
  for (const uid of ['boss', 'manager', 'employee']) await assertSucceeds(list(uid));
  for (const uid of ['other', 'outsider', 'owner']) await assertFails(list(uid));
});

test('un gerente guarda producto, stock y costo en una operación', async () => {
  const db = as('manager');
  await assertSucceeds(writeBatch(db)
    .set(doc(db, P1), product)
    .set(doc(db, 'restaurants/v1/inventoryItems/x'), { productId: 'p1', quantity: 1 })
    .set(doc(db, 'restaurants/v1/itemCosts/x'), { averageCostPrice: 2 })
    .commit());
});

test('solo ADMIN y gerentes lo crean; solo un ADMIN lo borra', async () => {
  await assertSucceeds(setDoc(doc(as('boss'), P1), product));
  await assertFails(setDoc(doc(as('employee'), P1), product));
  // Donde es empleado no le alcanza, aunque sea gerente en otro local.
  await assertSucceeds(setDoc(doc(as('manager'), 'companies/c1/staff/manager'), { venueId: 'v2' }));
  await assertFails(setDoc(doc(as('manager'), P1), product));
  await assertFails(deleteDoc(doc(as('manager'), P1)));
  await assertSucceeds(deleteDoc(doc(as('boss'), P1)));
});

test('anotarse en la ficha no abre una empresa ajena', async () => {
  // Con un local propio, con uno de la empresa donde no trabaja, o por otro.
  for (const venueId of ['r1', 'v1']) {
    await assertSucceeds(setDoc(doc(as('owner'), 'companies/c1/staff/owner'), { venueId }));
    await assertFails(list('owner'));
  }
  await assertFails(setDoc(doc(as('owner'), 'companies/c1/staff/manager'), { venueId: 'r1' }));
});

test('quien pierde el acceso al local deja de ver el catálogo', async () => {
  await assertSucceeds(updateDoc(doc(as('boss'), 'restaurants/v2'), {
    assignedUsers: arrayRemove('employee'), 'userRoles.employee': deleteField(),
  }));
  await assertFails(list('employee'));
});
