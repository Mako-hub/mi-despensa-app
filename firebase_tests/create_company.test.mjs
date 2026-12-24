import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, updateDoc } from 'firebase/firestore';
import { createCompany, listVenues } from '../tool/create_company.mjs';
import { contextOf, createEnv, emailOf, seed } from './helpers.mjs';

const PROJECT = 'demo-mi-despensa';
const plan = { id: 'g1', name: 'Grupo', admins: [emailOf('owner')], venues: ['r1', 'r2'] };

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const as = (uid) => contextOf(env, uid).firestore();
const read = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (ctx) => {
    data = (await getDoc(doc(ctx.firestore(), path))).data();
  });
  return data;
};

test('el ensayo no cambia nada', async () => {
  const before = await read('restaurants/r1');
  assert.deepEqual(await createCompany(PROJECT, plan),
    { created: true, venues: 2, demoted: ['other en r2'] });
  assert.deepEqual(await read('restaurants/r1'), before);
  assert.equal(await read('companies/g1'), undefined);
});

test('junta los locales sin perder stock ni roles', async () => {
  await createCompany(PROJECT, plan, { apply: true });
  const venue = await read('restaurants/r1');
  assert.equal(venue.name, 'Local r1');
  assert.equal(venue.companyId, 'g1');
  assert.deepEqual(venue.assignedUsers, ['manager', 'employee', 'viewer']);
  assert.equal(venue.userRoles.manager, 'UserRole.restaurantManager');
  assert.equal((await read('restaurants/r1/inventoryItems/i1')).quantity, 5);

  // El ADMIN pasa a manejar también el que no era suyo.
  await assertSucceeds(updateDoc(doc(as('owner'), 'restaurants/r2'), { name: 'X' }));
  await assertSucceeds(getDoc(doc(as('other'), 'restaurants/r2')));
  await assertFails(updateDoc(doc(as('other'), 'restaurants/r2'), { name: 'Y' }));

  // Repetirlo no hace nada.
  assert.deepEqual(await createCompany(PROJECT, plan, { apply: true }),
    { created: false, venues: 0, demoted: [] });
});

test('no acepta correos sin cuenta ni locales de otra empresa', async () => {
  await assert.rejects(createCompany(PROJECT, { ...plan, admins: ['nadie@test.com'] }));
  await assert.rejects(createCompany(PROJECT, { ...plan, venues: ['v1'] }));
  assert.ok((await listVenues(PROJECT)).some((v) => v.id === 'r1' && v.owner === emailOf('owner')));
});
