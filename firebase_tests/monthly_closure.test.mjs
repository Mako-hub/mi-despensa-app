import { after, before, beforeEach, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc } from 'firebase/firestore';
import { contextOf, createEnv, seed } from './helpers.mjs';

// "manager" es gerente en v1 y empleado en v2; "employee", empleado en los dos.
let env;
before(async () => { env = await createEnv(); });
after(() => env.cleanup());
beforeEach(() => seed(env));

const at = (uid, path, venue = 'v1') =>
  doc(contextOf(env, uid).firestore(), `restaurants/${venue}/${path}`);
const closure = (uid, extra = {}) => ({
  lines: [], areas: [], closedAt: new Date(), closedBy: uid, closedByName: uid, ...extra,
});
const close = (uid, extra, id = '2026-03', venue = 'v1') =>
  setDoc(at(uid, `monthlyClosures/${id}`, venue), closure(uid, extra));
const cost = (uid, venue = 'v1') =>
  setDoc(at(uid, 'closureCosts/2026-03', venue), { areas: { k: 5 }, waste: 1, unpriced: 0 });

test('cierra el mes solo quien administra el local', async () => {
  await assertSucceeds(close('manager'));
  await assertSucceeds(close('boss'));
  await assertFails(close('employee'));
  await assertFails(close('other'));
  await assertFails(close('manager', {}, '2026-03', 'v2'));
});

test('el cierre no admite plata, otro autor ni un mes inventado', async () => {
  await assertFails(close('manager', { totalCost: 9 }));
  await assertFails(close('manager', { closedBy: 'boss' }));
  await assertFails(close('manager', { lines: 'x' }));
  await assertFails(close('manager', {}, '2026-13'));
  await assertFails(close('manager', {}, '2026-3'));
});

test('el equipo ve el cierre, pero la plata solo quien administra', async () => {
  await close('manager');
  await assertSucceeds(cost('manager'));
  await assertFails(cost('employee'));
  await assertSucceeds(getDoc(at('employee', 'monthlyClosures/2026-03')));
  await assertFails(getDoc(at('other', 'monthlyClosures/2026-03')));
  await assertSucceeds(getDoc(at('manager', 'closureCosts/2026-03')));
  await assertFails(getDoc(at('employee', 'closureCosts/2026-03')));
  await assertFails(getDoc(at('other', 'closureCosts/2026-03')));
});

test('lo borra solo el dueño, al eliminar el local', async () => {
  await close('manager');
  await cost('manager');
  for (const path of ['monthlyClosures/2026-03', 'closureCosts/2026-03']) {
    await assertFails(deleteDoc(at('manager', path)));
    await assertFails(deleteDoc(at('employee', path)));
    await assertSucceeds(deleteDoc(at('boss', path)));
  }
});
