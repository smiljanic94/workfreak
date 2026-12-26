import { localTime, shiftDate } from './day.js';

/** Sandučić u memoriji sa izmišljenim podacima. Služi za probu bez telefona i bez servera. */
export function createDemoMailbox({ now = new Date(), timeZone = 'Europe/Belgrade', readOnly = false } = {}) {
  const today = localTime(now, timeZone).date;
  const meal = (id, time, name, kcal, protein_g, carbs_g, fat_g) => ({ id, time, name, kcal, protein_g, carbs_g, fat_g });
  const days = Array.from({ length: 13 }, (_, index) => {
    const back = 13 - index;
    return {
      date: shiftDate(today, -back),
      meals: [
        meal(`demo-${back}-1`, '09:10', 'Ovsena kaša sa skyrom', 480, 38, 58, 10),
        meal(`demo-${back}-2`, '14:00', 'Piletina i pirinač', 720 + (back % 4) * 40, 62, 78, 14),
        meal(`demo-${back}-3`, '19:40', 'Omlet i salata', 610 + (back % 3) * 50, 44, 18, 38),
      ],
      health: { steps: 6200 + back * 310, sleep_h: 7 + (back % 3) * 0.4, weight_kg: Number((92 + back * 0.1).toFixed(1)) },
    };
  });
  days.push({
    date: today,
    meals: [meal('demo-0-1', '00:05', 'Skyr i banana', 310, 32, 40, 2)],
    training: {
      name: 'Donji deo',
      exercises: [
        { id: 'donji/0', name: 'Goblet čučanj', prescription: '4 × 8', load: '24 kg', sets_done: 1, sets_total: 4 },
        { id: 'donji/1', name: 'Rumunsko mrtvo dizanje', prescription: '3 × 10', load: '40 kg', sets_done: 0, sets_total: 3 },
      ],
    },
    health: { steps: 3100, sleep_h: 7.2, weight_kg: 92 },
  });
  const snapshot = {
    made_at: now.toISOString(),
    time_zone: timeZone,
    read_only: readOnly,
    goals: { kcal: 2300, protein_g: 160 },
    notes: ['Ne jede ribu', 'Trenira ujutru'],
    days,
  };
  const changes = [];
  return {
    read: async () => structuredClone({ snapshot, changes }),
    add: async (change) => void changes.push(structuredClone(change)),
  };
}
