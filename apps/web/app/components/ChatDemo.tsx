"use client";

import { useState } from "react";

import { fmt } from "./format";
import { Icon } from "./Icon";
import { KcalBar } from "./KcalBar";

type Talk = {
  ask: string;
  short: string;
  answer: string;
  /** Upis koji asistent napravi; bez njega je odgovor samo tekst. */
  entry?: { title: string; sub: string; bg: string; kcal: number };
  undone?: string;
};

const goal = 2200;

const talks: Talk[] = [
  {
    ask: "Pojeo sam dve kriške bureka sa sirom i jogurt.",
    short: "Pojeo sam burek",
    entry: {
      title: "Burek sa sirom i jogurt",
      sub: "720 kcal · 26 g proteina",
      bg: "var(--peach)",
      kcal: 720,
    },
    answer: "Ostalo ti je 450 kcal. Za večeru biraj nešto sa više proteina.",
    undone: "Upis je poništen. Ostaje ti 1.170 kcal.",
  },
  {
    ask: "Završio sam čučanj, 100 na 5, četiri serije.",
    short: "Završio sam čučanj",
    entry: {
      title: "Čučanj sa šipkom",
      sub: "4 × 5 · 100 kg",
      bg: "var(--sage)",
      kcal: 0,
    },
    answer: "Sledeće je rumunsko mrtvo dizanje, 4 serije sa 90 kg.",
    undone: "Serije su obrisane.",
  },
  {
    ask: "Koliko mi je ostalo za danas?",
    short: "Koliko mi je ostalo?",
    answer:
      "Ostalo ti je 1.170 kcal i 76 g proteina. Do cilja fali još 580 koraka.",
  },
  {
    ask: "Popio sam dva piva.",
    short: "Popio sam dva piva",
    entry: {
      title: "Pivo, 2 × 0,5 l",
      sub: "420 kcal",
      bg: "var(--butter)",
      kcal: 420,
    },
    answer: "Ostalo ti je 750 kcal. Večeraj pre sledećeg.",
    undone: "Upis je poništen. Ostaje ti 1.170 kcal.",
  },
];

export function ChatDemo() {
  const [index, setIndex] = useState(0);
  const [undone, setUndone] = useState(false);
  const talk = talks[index];
  const eaten = 1030 + (undone ? 0 : (talk.entry?.kcal ?? 0));

  return (
    <div className="chat">
      <div className="chat-sum">
        <Icon name="flame" size={28} />
        <strong>{fmt(eaten)}</strong>
        <span>/ {fmt(goal)}</span>
        <KcalBar eaten={eaten} goal={goal} />
      </div>

      <div className="chat-log" aria-live="polite" key={index}>
        <p className="bubble">
          <Icon name="mic" size={16} stroke={2.4} />
          {talk.ask}
        </p>
        {talk.entry && (
          <div
            className="entry"
            style={{ background: talk.entry.bg }}
            data-undone={undone}
          >
            <span>
              <strong>{talk.entry.title}</strong>
              <small>
                {undone ? "poništeno" : "upisano"} · {talk.entry.sub}
              </small>
            </span>
            <button
              type="button"
              aria-label={undone ? "Vrati upis" : "Poništi upis"}
              onClick={() => setUndone(!undone)}
            >
              <Icon name={undone ? "plus" : "undo"} stroke={2.4} />
            </button>
          </div>
        )}
        <p className="answer">{undone ? talk.undone : talk.answer}</p>
      </div>

      <div className="chips" role="group" aria-label="Primeri poruka">
        {talks.map((t, i) => (
          <button
            key={t.short}
            type="button"
            aria-pressed={i === index}
            onClick={() => {
              setIndex(i);
              setUndone(false);
            }}
          >
            {t.short}
          </button>
        ))}
      </div>
    </div>
  );
}
