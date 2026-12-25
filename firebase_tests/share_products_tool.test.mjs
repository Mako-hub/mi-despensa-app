import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { collection, doc, getDocs, setDoc } from 'firebase/firestore';
import { shareProducts } from '../tool/share_products.mjs';
import { createEnv, seed } from './helpers.mjs';

const PROJECT = 'demo-mi-despensa';
let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const read = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (ctx) => {
    data = Object.fromEntries((await getDocs(collection(ctx.firestore(), path)))
      .docs.map((d) => [d.id, d.data()]));
  });
  return data;
};

test('pasa los productos a la empresa una sola vez y avisa los repetidos', async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const put = (path, data) => setDoc(doc(ctx.firestore(), path), data);
    await put('restaurants/v1/categories/c', { name: 'Vajilla' });
    await put('restaurants/v1/products/a', { name: 'Plato', categoryId: 'c' });
    await put('restaurants/v2/products/b', { name: 'plato ' });
  });
  const expected = { moved: 2, repeated: ['plato: Local v1, Local v2'] };
  assert.deepEqual(await shareProducts(PROJECT), expected);
  assert.deepEqual(await read('companies/c1/products'), {});

  assert.deepEqual(await shareProducts(PROJECT, { apply: true }), expected);
  const shared = await read('companies/c1/products');
  assert.deepEqual(Object.keys(shared), ['a', 'b']);
  assert.equal(shared.a.categoryName, 'Vajilla');
  assert.deepEqual(await read('restaurants/v1/products'), {});
  // El de un local sin empresa queda donde estaba.
  assert.deepEqual(Object.keys(await read('restaurants/r1/products')), ['p1']);
  assert.deepEqual(await shareProducts(PROJECT, { apply: true }), { moved: 0, repeated: [] });
});
