import { randomUUID } from 'node:crypto';

import { McpServer } from '@modelcontextprotocol/server';
import * as z from 'zod/v4';

import { currentDays, describeDay, describeHistory, localTime, shiftDate } from './day.js';
import { PairingLost } from './mailbox.js';
import { COMMAND } from './pairing.js';

// Tekstove ispod čitaju agenti, a ne korisnik, pa su na engleskom.
const INSTRUCTIONS = `Workfreak holds one person's meals, training and goals. Their iPhone has the original data and shares a copy.
Call get_day before giving advice about today. Use the totals and what is left from the results instead of adding numbers yourself.
Entries you log show up in the app the next time it is opened on the iPhone. The copy can be old: meals, training and health numbers added on the phone after that are missing. Check shared_minutes_ago, and if it is many hours, say so.
Never suggest making up for a bad day by starving or by extra training.`;

const NOT_PAIRED = `This computer is not paired with a phone, or the phone disconnected it. Ask the user to run this in a terminal and scan the QR code in the Workfreak app: ${COMMAND} pair --server https://<server address>`;
const NOTHING_SHARED = 'The phone is paired but has not shared any data yet. Ask the user to open Workfreak on the iPhone.';
const REPEAT_MS = 2 * 60_000;

const amount = (max, text) => z.number().min(0).max(max).transform(Math.round).describe(text);
const date = z.iso.date();
const time = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);
const mealName = z.string().trim().min(1).max(80);

/** `connect` vraća sandučić, ili `null` dok računar nije povezan. */
export function createTools({ connect, now = () => new Date() }) {
  // Izmene ovog programa: po njima se prepoznaje ponovljen poziv i kad je telefon već preuzeo prvi.
  const logged = [];
  const deleted = new Set();
  let queue = Promise.resolve();
  // Upisi idu jedan po jedan, da dva ista poziva u isto vreme ne naprave dva obroka.
  const inOrder = (work) => {
    const result = queue.then(work);
    queue = result.catch(() => {});
    return result;
  };

  async function load() {
    const mailbox = await connect();
    if (!mailbox) throw new Error(NOT_PAIRED);
    let state;
    try {
      state = await mailbox.read();
    } catch (error) {
      throw error instanceof PairingLost ? new Error(NOT_PAIRED) : error;
    }
    if (!state.snapshot) throw new Error(NOTHING_SHARED);
    const at = now();
    return { mailbox, ...state, days: currentDays(state.snapshot, state.changes), at, ...localTime(at, state.snapshot.time_zone) };
  }

  /** Upisuje izmenu i vraća dan kakav je posle nje. */
  async function save(state, change, day) {
    if (state.snapshot.read_only) {
      throw new Error('This computer may only read. The user can allow changes in the Workfreak app, on the Agents screen.');
    }
    try {
      await state.mailbox.add({ made_at: state.at.toISOString(), ...change });
    } catch (error) {
      throw error instanceof PairingLost ? new Error(NOT_PAIRED) : error;
    }
    const days = currentDays(state.snapshot, [...state.changes, change]);
    const { meals, totals, left, training } = describeDay({ ...state, days, date: day, now: state.at });
    return { saved: true, date: day, totals, ...(left ? { left } : {}), meals: meals.length, days, training };
  }

  function findMeal(state, id) {
    for (const day of state.days.values()) {
      const meal = day.meals.find((item) => item.id === id);
      if (meal) return { meal, day };
    }
    const known = (state.days.get(state.date)?.meals ?? []).map((item) => `${item.name} = ${item.id}`);
    throw new Error(`No meal with id "${id}". Today's meals: ${known.join(', ') || 'none'}. Call get_day with a date for other days.`);
  }

  return {
    getDay: async ({ date: wanted }) => {
      const state = await load();
      return describeDay({ ...state, date: wanted ?? state.date, now: state.at });
    },

    getHistory: async ({ days: count }) => {
      const state = await load();
      return describeHistory({ ...state, count, now: state.at });
    },

    logMeal: ({ date: day, time: at, again, ...meal }, agent) =>
      inOrder(async () => {
        const state = await load();
        const target = day ?? state.date;
        if (target > state.date) throw new Error(`${target} is in the future. Today is ${state.date}.`);
        if (target < shiftDate(state.date, -90)) throw new Error('Meals can be logged up to 90 days back.');

        const gone = new Set([...deleted, ...state.changes.filter((item) => item.action === 'delete_meal').map((item) => item.meal_id)]);
        // Obrisan obrok sme ponovo da se upiše, a isti obrok u drugo navedeno vreme je drugi obrok.
        const same = (item) =>
          !gone.has(item.meal.id) &&
          (at === undefined || at === item.meal.time) &&
          item.date === target &&
          item.meal.name.toLowerCase() === meal.name.toLowerCase() &&
          item.meal.kcal === meal.kcal &&
          state.at - new Date(item.made_at) < REPEAT_MS;
        const earlier = [...state.changes.filter((item) => item.action === 'log_meal'), ...logged].find(same);
        if (earlier && !again) {
          const { totals, left } = describeDay({ ...state, date: target, now: state.at });
          return {
            saved: false,
            reason: 'The same meal was logged less than two minutes ago, so it was not added twice. If the person had a second portion, call again with again set to true.',
            meal_id: earlier.meal.id,
            totals,
            ...(left ? { left } : {}),
          };
        }

        const change = {
          action: 'log_meal',
          agent,
          date: target,
          meal: { id: randomUUID(), time: at ?? (target === state.date ? state.time : '12:00'), ...meal },
        };
        const { days: _, training: __, ...result } = await save(state, change, target);
        logged.push({ ...change, made_at: state.at.toISOString() });
        return { ...result, meal_id: change.meal.id };
      }),

    updateMeal: ({ meal_id: id, ...fields }, agent) =>
      inOrder(async () => {
        const changed = Object.fromEntries(Object.entries(fields).filter(([, value]) => value !== undefined));
        if (Object.keys(changed).length === 0) throw new Error('Nothing to change. Send at least one field besides meal_id.');
        const state = await load();
        const { day } = findMeal(state, id);
        const { days, training: _, ...result } = await save(state, { action: 'update_meal', agent, meal_id: id, fields: changed }, day.date);
        return { ...result, meal: days.get(day.date).meals.find((item) => item.id === id) };
      }),

    deleteMeal: ({ meal_id: id }, agent) =>
      inOrder(async () => {
        const state = await load();
        const { meal, day } = findMeal(state, id);
        const { days: _, training: __, ...result } = await save(state, { action: 'delete_meal', agent, meal_id: id }, day.date);
        deleted.add(id);
        // Ceo obrok ostaje u odgovoru, da agent može da ga vrati.
        return { ...result, deleted: meal };
      }),

    logSets: ({ exercise_id: id, sets_done: done }, agent) =>
      inOrder(async () => {
        const state = await load();
        const training = state.days.get(state.date)?.training;
        if (!training) throw new Error("The phone has not shared today's training yet. Ask the user to open Workfreak on the iPhone.");
        const exercise = training.exercises.find((item) => item.id === id);
        if (!exercise) {
          const known = training.exercises.map((item) => `${item.name} = ${item.id}`).join(', ');
          throw new Error(`No exercise with id "${id}" today. Today's exercises: ${known}.`);
        }
        if (done > exercise.sets_total) throw new Error(`${exercise.name} has ${exercise.sets_total} sets. Send the total done, not an addition.`);
        const result = await save(state, { action: 'log_sets', agent, date: state.date, exercise_id: id, sets_done: done }, state.date);
        return { saved: true, training: result.training };
      }),
  };
}

export function createServer(options) {
  // Alati se prave jednom po programu, a ne po vezi, da se ponovljen poziv prepozna i posle prekida.
  const tools = options.tools ?? createTools(options);
  const server = new McpServer({ name: 'workfreak', version: '0.1.0' }, { instructions: INSTRUCTIONS });

  const add = (name, config, run) =>
    server.registerTool(name, { ...config, annotations: { openWorldHint: false, ...config.annotations } }, async (input, ctx) => {
      const client =
        ctx?.mcpReq?.envelope?.['io.modelcontextprotocol/clientInfo'] ?? server.server.getClientVersion?.() ?? {};
      const agent = String(client.title ?? client.name ?? 'agent').slice(0, 40);
      const result = await run(input, agent);
      return { content: [{ type: 'text', text: JSON.stringify(result) }] };
    });

  add(
    'get_day',
    {
      title: 'See a day',
      description:
        "Everything about one day: meals with their ids, totals, what is left of today's goals, training with exercise ids, health numbers if shared, and notes about the person. A negative number in left means over the goal. Entries marked waiting have not reached the phone yet but are already counted.",
      inputSchema: z.object({ date: date.optional().describe('YYYY-MM-DD. Leave out for today.') }),
      annotations: { readOnlyHint: true },
    },
    tools.getDay,
  );
  add(
    'get_history',
    {
      title: 'See past days',
      description: 'One row per day with calories, macros, sets and shared health numbers, plus the daily average. Use it for trends. Days with no data are left out.',
      inputSchema: z.object({ days: z.number().int().min(1).max(90).default(7).describe('How many days back, counting today') }),
      annotations: { readOnlyHint: true },
    },
    tools.getHistory,
  );
  add(
    'log_meal',
    {
      title: 'Log a meal',
      description:
        'Logs something the person ate. Estimate realistic numbers for the whole portion if they were not given. Log only what was eaten, not ideas or plans. Returns the new totals.',
      inputSchema: z.object({
        name: mealName.describe('Short name in the language the person uses'),
        kcal: amount(5000, 'Calories for the whole portion'),
        protein_g: amount(500, 'Protein in grams'),
        carbs_g: amount(1000, 'Carbs in grams'),
        fat_g: amount(500, 'Fat in grams'),
        date: date.optional().describe('YYYY-MM-DD. Leave out for today.'),
        time: time.optional().describe('HH:MM, 24-hour. Leave out for now.'),
        again: z.boolean().optional().describe('Leave out normally. Set to true to log a second, separate portion of a meal you logged moments ago.'),
      }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: false },
    },
    tools.logMeal,
  );
  add(
    'update_meal',
    {
      title: 'Correct a meal',
      description: 'Changes a logged meal. Send only the fields that change. Get meal_id from get_day.',
      inputSchema: z.object({
        meal_id: z.string(),
        name: mealName.optional(),
        kcal: amount(5000, 'Calories for the whole portion').optional(),
        protein_g: amount(500, 'Protein in grams').optional(),
        carbs_g: amount(1000, 'Carbs in grams').optional(),
        fat_g: amount(500, 'Fat in grams').optional(),
        time: time.optional().describe('HH:MM, 24-hour'),
      }),
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: true },
    },
    tools.updateMeal,
  );
  add(
    'delete_meal',
    {
      title: 'Delete a meal',
      description: 'Deletes a logged meal and returns it, so it can be logged again if that was a mistake. Get meal_id from get_day.',
      inputSchema: z.object({ meal_id: z.string() }),
      annotations: { readOnlyHint: false, destructiveHint: true, idempotentHint: false },
    },
    tools.deleteMeal,
  );
  add(
    'log_sets',
    {
      title: 'Log sets',
      description: "Sets how many sets of one of today's exercises are done. It is the total, not an addition: after the second set send 2. Get exercise_id from get_day.",
      inputSchema: z.object({ exercise_id: z.string(), sets_done: z.number().int().min(0).max(20).describe('Total sets done so far') }),
      annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true },
    },
    tools.logSets,
  );
  return server;
}
