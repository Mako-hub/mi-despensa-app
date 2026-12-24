import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  deleteDoc, doc, getDoc, increment, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';
import { contextOf, createEnv, seed } from './helpers.mjs';

// "manager" es gerente en v1 y empleado en v2; "employee", empleado en los dos.
let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const as = (uid) => contextOf(env, uid).firestore();
const orderPath = 'restaurants/v1/purchaseOrders/o1';
const costPath = 'restaurants/v1/orderCosts/o1';
const line = { productId: 'p1', productName: 'Vino', unit: 'l', factor: 6, ordered: 3, received: 0, closed: false };
const order = (uid, extra = {}) => ({
  number: 1, supplierId: 's1', supplierName: 'Mar', status: 'sent',
  lines: { i1: line }, createdAt: new Date(), createdBy: uid,
  createdByName: uid, expectedAt: null, note: null, ...extra,
});
const closing = (uid, status) => ({
  status, closedAt: new Date(), closedBy: uid, closedByName: uid,
});
const seedOrder = (extra) => env.withSecurityRulesDisabled(async (ctx) => {
  await setDoc(doc(ctx.firestore(), orderPath), order('manager', extra));
  await setDoc(doc(ctx.firestore(), costPath), { lines: { i1: { expected: 9 } } });
});

test('el pedido lo hace quien administra, a su nombre', async () => {
  const create = (uid, data = order(uid)) => setDoc(doc(as(uid), orderPath), data);
  await assertFails(create('employee'));
  await assertFails(create('other'));
  await assertFails(create('manager', order('boss')));
  await assertFails(create('manager', order('manager', { status: 'received' })));
  await assertFails(create('manager', order('manager', { total: 90 })));
  await assertFails(create('manager', order('manager', { lines: {} })));
  await assertSucceeds(create('manager'));
});

test('los precios los ve solo quien administra', async () => {
  await seedOrder();
  await assertSucceeds(getDoc(doc(as('employee'), orderPath)));
  await assertFails(getDoc(doc(as('employee'), costPath)));
  await assertSucceeds(getDoc(doc(as('manager'), costPath)));
  await assertFails(getDoc(doc(as('other'), orderPath)));
});

const receive = (uid, extra = {}, lines = { i1: { received: increment(3) } }) =>
  setDoc(doc(as(uid), orderPath), { lines, ...extra }, { merge: true });

test('un empleado recibe por partes y lo cierra', async () => {
  await seedOrder();
  await assertFails(receive('other'));
  await assertSucceeds(receive('employee', {}, { i1: { received: increment(1) } }));
  await assertSucceeds(receive('employee', closing('employee', 'received')));
  // Cerrado ya no cambia.
  await assertFails(receive('employee'));
  await assertFails(receive('manager', closing('manager', 'cancelled')));
});

test('al recibir no se agregan productos ni se cambia el pedido', async () => {
  await seedOrder();
  await assertFails(receive('employee', {}, { i2: line }));
  await assertFails(receive('employee', { number: 7 }));
  await assertFails(receive('employee', closing('manager', 'received')));
});

test('cancelar es de quien administra', async () => {
  await seedOrder();
  const cancel = (uid) => updateDoc(doc(as(uid), orderPath), closing(uid, 'cancelled'));
  await assertFails(cancel('employee'));
  await assertSucceeds(cancel('manager'));
  await assertFails(deleteDoc(doc(as('manager'), orderPath)));
  await assertSucceeds(deleteDoc(doc(as('boss'), orderPath)));
});

test('un pedido de 100 productos se hace y se recibe de una vez', async () => {
  const ids = Array.from({ length: 100 }, (_, i) => `x${i}`);
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const batch = writeBatch(db);
    for (const id of ids) batch.set(doc(db, `restaurants/v1/inventoryItems/${id}`), { quantity: 1 });
    await batch.commit();
  });
  const db = as('manager');
  const item = (id) => doc(db, `restaurants/v1/inventoryItems/${id}`);
  const create = writeBatch(db)
    .set(doc(db, orderPath), order('manager', {
      lines: Object.fromEntries(ids.map((id) => [id, line])),
    }))
    .set(doc(db, costPath), { lines: {} });
  for (const id of ids) create.update(item(id), { onShoppingList: false, quantityToBuy: 0 });
  await assertSucceeds(create.commit());

  const arrive = writeBatch(db)
    .set(doc(db, orderPath), {
      ...closing('manager', 'received'),
      lines: Object.fromEntries(ids.map((id) => [id, { received: increment(3) }])),
    }, { merge: true })
    .set(doc(db, costPath), {
      lines: Object.fromEntries(ids.map((id) => [id, { paid: increment(27) }])),
    }, { merge: true });
  for (const id of ids) {
    arrive.update(item(id), { quantity: increment(18) })
      .set(doc(db, `restaurants/v1/itemCosts/${id}`), { averageCostPrice: 1 })
      .set(doc(db, `activityLog/l-${id}`), {
        eventType: 'STOCK_CHANGE', userId: 'manager', restaurantId: 'v1',
        timestamp: new Date(), details: { diff: 18, orderNumber: 1 },
      })
      .set(doc(db, `restaurants/v1/logCosts/l-${id}`), { purchasePrice: 9 });
  }
  await assertSucceeds(arrive.commit());
});
