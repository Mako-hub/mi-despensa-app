import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { doc, getDoc, setDoc, Timestamp } from 'firebase/firestore';
import { moveCosts } from '../tool/move_costs.mjs';
import { createEnv, seed } from './helpers.mjs';

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const PROJECT = 'demo-mi-despensa';
const ITEM = 'restaurants/r1/inventoryItems/i1';
const at = Timestamp.fromMillis(1000);
const put = (path, data) => env.withSecurityRulesDisabled(
  (ctx) => setDoc(doc(ctx.firestore(), path), data));
const read = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (ctx) => {
    data = (await getDoc(doc(ctx.firestore(), path))).data();
  });
  return data;
};

test('pasa los precios sin tocar el resto y se puede repetir', async () => {
  await put(ITEM, { quantity: 5, averageCostPrice: 2.5, lastPurchasePrice: null });
  await put('activityLog/w1', {
    restaurantId: 'r1', timestamp: at, details: { quantity: 2, unitCost: 2.5, estimatedLoss: 5 },
  });

  assert.deepEqual(await moveCosts(PROJECT), { items: 1, logs: 1, skipped: 0 });
  assert.equal((await read(ITEM)).averageCostPrice, 2.5, 'sin --apply no cambia nada');

  await moveCosts(PROJECT, { apply: true });
  assert.deepEqual(await read(ITEM), { quantity: 5 });
  assert.deepEqual(await read('restaurants/r1/itemCosts/i1'), { averageCostPrice: 2.5, lastPurchasePrice: null });
  assert.deepEqual((await read('activityLog/w1')).details, { quantity: 2 });
  assert.deepEqual(await read('restaurants/r1/logCosts/w1'), { unitCost: 2.5, estimatedLoss: 5, timestamp: at });

  assert.deepEqual(await moveCosts(PROJECT, { apply: true }), { items: 0, logs: 0, skipped: 0 });
});

test('no pisa un precio que ya está en el lugar nuevo', async () => {
  await put(ITEM, { quantity: 5, averageCostPrice: 2 });
  await put('restaurants/r1/itemCosts/i1', { averageCostPrice: 7 });
  await moveCosts(PROJECT, { apply: true });
  assert.deepEqual(await read(ITEM), { quantity: 5 });
  assert.deepEqual(await read('restaurants/r1/itemCosts/i1'), { averageCostPrice: 7 });
});
