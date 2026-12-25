import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { getBytes, ref, uploadBytes } from 'firebase/storage';
import { contextOf, createEnv, seed } from './helpers.mjs';

let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const MAX_BYTES = 5 * 1024 * 1024;
const photo = (uid, path = 'restaurants/r1/products/p1') =>
  ref(contextOf(env, uid).storage(), path);
const upload = (target, size = 8, contentType = 'image/jpeg') =>
  uploadBytes(target, new Uint8Array(size), { contentType });

test('solo dueño y encargado suben fotos de su local', async () => {
  await assertSucceeds(upload(photo('owner')));
  await assertSucceeds(upload(photo('manager')));
  await assertSucceeds(upload(photo('admin')));
  for (const uid of ['employee', 'viewer', 'other', 'outsider']) {
    await assertFails(upload(photo(uid)));
  }
});

test('las fotos se leen solo dentro del local', async () => {
  await upload(photo('owner'));
  await assertSucceeds(getBytes(photo('viewer')));
  await assertFails(getBytes(photo('other')));
});

test('rechaza archivos grandes o que no son imagen', async () => {
  await assertFails(upload(photo('owner'), MAX_BYTES + 1));
  await assertFails(upload(photo('owner'), 8, 'text/html'));
});

test('la carpeta global anterior ya no admite escrituras', async () => {
  await assertFails(upload(photo('outsider', 'products/p1')));
});

test('el ADMIN sube fotos en todos los locales de su empresa', async () => {
  for (const id of ['v1', 'v2']) {
    const path = `restaurants/${id}/products/p1`;
    await assertSucceeds(upload(photo('boss', path)));
    await assertSucceeds(getBytes(photo('employee', path)));
    await assertFails(upload(photo('other', path)));
  }
});
