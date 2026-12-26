// Računanje nad presekom sa telefona. Bez mreže i bez sata: trenutak se uvek prosleđuje.
// Oblik preseka i izmena opisan je u docs/mailbox.md.

const MACROS = ['kcal', 'protein_g', 'carbs_g', 'fat_g'];

/** Datum i sat u vremenskoj zoni telefona. */
export function localTime(now, timeZone) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('en-CA', {
      timeZone,
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      hourCycle: 'h23',
    })
      .formatToParts(now)
      .map((part) => [part.type, part.value]),
  );
  return { date: `${parts.year}-${parts.month}-${parts.day}`, time: `${parts.hour}:${parts.minute}` };
}

/** Dani iz preseka sa već ucrtanim izmenama koje telefon još nije preuzeo. */
export function currentDays(snapshot, changes) {
  const days = new Map();
  for (const day of structuredClone(snapshot.days ?? [])) {
    const training = day.training ? { ...day.training, exercises: day.training.exercises ?? [] } : undefined;
    days.set(day.date, { ...day, meals: day.meals ?? [], training });
  }
  const findMeal = (id) => {
    for (const day of days.values()) {
      const index = day.meals.findIndex((meal) => meal.id === id);
      if (index >= 0) return { day, index };
    }
    return null;
  };
  for (const change of changes) {
    if (change.action === 'log_meal') {
      // Presek možda već sadrži ovaj obrok, ako je pročitan između dva čuvanja.
      if (findMeal(change.meal.id)) continue;
      if (!days.has(change.date)) days.set(change.date, { date: change.date, meals: [] });
      days.get(change.date).meals.push({ ...change.meal, waiting: true });
    } else if (change.action === 'update_meal') {
      const found = findMeal(change.meal_id);
      if (found) Object.assign(found.day.meals[found.index], change.fields, { waiting: true });
    } else if (change.action === 'delete_meal') {
      const found = findMeal(change.meal_id);
      if (found) found.day.meals.splice(found.index, 1);
    } else if (change.action === 'log_sets') {
      const exercise = days.get(change.date)?.training?.exercises.find((item) => item.id === change.exercise_id);
      if (exercise) Object.assign(exercise, { sets_done: change.sets_done, waiting: true });
    }
  }
  for (const day of days.values()) day.meals.sort((a, b) => (a.time ?? '').localeCompare(b.time ?? ''));
  return days;
}

export function totals(meals) {
  const sum = Object.fromEntries(MACROS.map((key) => [key, 0]));
  for (const meal of meals) for (const key of MACROS) sum[key] += meal[key] ?? 0;
  return sum;
}

function sharedAt(snapshot, now) {
  const { date, time } = localTime(new Date(snapshot.made_at), snapshot.time_zone);
  const minutes = Math.max(0, Math.round((now - new Date(snapshot.made_at)) / 60_000));
  return { shared_by_phone_at: `${date} ${time}`, shared_minutes_ago: minutes };
}

export function describeDay({ snapshot, days, date, now }) {
  const today = localTime(now, snapshot.time_zone).date;
  const day = days.get(date);
  const meals = day?.meals ?? [];
  const eaten = totals(meals);
  const goals = snapshot.goals;
  return {
    date,
    is_today: date === today,
    meals,
    totals: eaten,
    ...(date === today && goals
      ? { goals, left: Object.fromEntries(Object.entries(goals).map(([key, goal]) => [key, goal - (eaten[key] ?? 0)])) }
      : {}),
    ...(day || date === today ? {} : { no_data: 'The phone shared nothing for this day. That does not mean nothing was eaten.' }),
    training: day?.training ?? null,
    ...(day?.health ? { health: day.health } : {}),
    ...(date === today ? { notes: snapshot.notes ?? [] } : {}),
    ...sharedAt(snapshot, now),
  };
}

export function describeHistory({ snapshot, days, count, now }) {
  const { date: today, time } = localTime(now, snapshot.time_zone);
  const rows = [];
  for (let back = count - 1; back >= 0; back -= 1) {
    const date = shiftDate(today, -back);
    const day = days.get(date);
    if (!day) continue;
    rows.push({
      date,
      meals: day.meals.length,
      ...totals(day.meals),
      ...(day.training ? { sets_done: day.training.exercises.reduce((sum, item) => sum + item.sets_done, 0) } : {}),
      ...(day.health ?? {}),
    });
  }
  // Današnji dan još traje, dan poslednjeg preseka je možda deljen na pola, a dan bez obroka nije dan bez hrane.
  const sharedOn = localTime(new Date(snapshot.made_at), snapshot.time_zone).date;
  const full = rows.filter((row) => row.meals > 0 && row.date < sharedOn);
  const average = Object.fromEntries(
    MACROS.map((key) => [key, full.length ? Math.round(full.reduce((sum, row) => sum + row[key], 0) / full.length) : null]),
  );
  return {
    days: rows,
    average_per_day: { ...average, days_counted: full.length, note: 'Leaves out today, days with no meals logged, and any day the phone had not finished when it last shared.' },
    ...(snapshot.goals ? { goals: snapshot.goals } : {}),
    now: `${today} ${time}`,
    ...sharedAt(snapshot, now),
  };
}

export function shiftDate(date, days) {
  const value = new Date(`${date}T12:00:00Z`);
  value.setUTCDate(value.getUTCDate() + days);
  return value.toISOString().slice(0, 10);
}
