// The Web overlay supplies this config. Events and checkpoints outlive the
// service; authorization to run another round does not.
import assert from 'node:assert/strict';
import { join, resolve } from 'node:path';
import test from 'node:test';
import { pathToFileURL } from 'node:url';

const prefix = process.env.DSH_PREFIX;
const load = (name, file = 'index.js') =>
  import(pathToFileURL(join(resolve(prefix), 'node_modules/@deepseek-ai', name, 'lib', file)));

async function host(t, checkpoint) {
  const { Context } = await load('cordis');
  const { GoalService, goalProjectionDefinition: projection } = await load('dsh-goal');
  const ctx = new Context();
  t.after(() => ctx.fiber.dispose());
  const events = [];
  let state = checkpoint ? projection.stateSchema.parse(JSON.parse(checkpoint)) : projection.init();
  const session = {
    id: 'fixture',
    get seq() { return events.length; },
    append(type, data) {
      const event = { seq: events.length, type, data };
      events.push(event);
      state = projection.apply(state, event);
      return event;
    },
  };
  const agent = { id: session.id, session };
  ctx.provide('agents', new Map([[agent.id, agent]]));
  ctx.provide('sessionProjections', { register: () => ({ stateOf: () => state }) });
  await ctx.plugin(GoalService, { defaultMaxGoalRounds: 'unlimited' });
  const round = (goal, round) => session.append('user/message', {
    source: { kind: 'goal', goalId: goal.id, revision: goal.revision, round },
  });
  return { goals: ctx.goals, agent, events, round, save: () => JSON.stringify(state) };
}

test('unlimited goals survive replay and checkpoint restore past 256 rounds', { skip: !prefix }, async t => {
  const { foldGoal } = await load('dsh-goal');
  const first = await host(t);
  const created = first.goals.create(first.agent, { objective: 'keep going' });
  assert.equal(created.maxGoalRounds, 'unlimited');
  assert.equal(created.activation, 'armed');
  for (let round = 1; round <= 257; round++) first.round(created, round);
  assert.equal(foldGoal(first.events).roundsStarted, 257);
  const restored = await host(t, first.save());
  const saved = restored.goals.get(restored.agent);
  assert.equal(saved.activation, 'disarmed');
  assert.equal(saved.maxGoalRounds, 'unlimited');
  const resumed = restored.goals.resume(restored.agent, saved);
  assert.equal(resumed.activation, 'armed');
  restored.round(resumed, 258);
  assert.equal(restored.goals.get(restored.agent).roundsStarted, 258);
});

test('an explicit positive round cap still binds a restored goal', { skip: !prefix }, async t => {
  const first = await host(t);
  assert.throws(() => first.goals.create(first.agent, { objective: 'invalid', maxGoalRounds: 0 }), /positive/);
  const created = first.goals.create(first.agent, { objective: 'once', maxGoalRounds: 1 });
  first.round(created, 1);
  const { goals, agent } = await host(t, first.save());
  assert.equal(goals.get(agent).maxGoalRounds, 1);
  assert.throws(() => goals.resume(agent, created), /exhausted/);
});

test('goal create and edit wire codecs carry both caps', { skip: !prefix }, async () => {
  const { TYPERT } = await load('dsh-goal', 'typert.host.js');
  const { TYPERT_REMOTE } = await load('dsh-goal', 'typert.remote-client.js');
  for (const method of ['create', 'edit']) {
    const host = TYPERT.invocations.find(item => item.method === method);
    for (const call of [host, TYPERT_REMOTE.spec.methods[`goals/${method}`]]) {
      const request = call.parameters.at(-1).codec.create();
      for (const maxGoalRounds of [3, 'unlimited']) {
        assert.equal(request.parse({ objective: 'work', maxGoalRounds }).maxGoalRounds, maxGoalRounds);
      }
    }
  }
});
