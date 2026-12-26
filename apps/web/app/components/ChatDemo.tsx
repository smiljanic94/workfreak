"use client";

import { useState } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { numbers } from "./format";
import { Icon } from "./Icon";
import { KcalBar } from "./KcalBar";

const goal = 2200;

const talks = [
  { key: "burek", bg: "var(--peach)", kcal: 720 },
  { key: "squat", bg: "var(--sage)", kcal: 0 },
  { key: "left", bg: "", kcal: 0 },
  { key: "beer", bg: "var(--butter)", kcal: 420 },
] as const;

export function ChatDemo({
  lang,
  t,
}: {
  lang: Lang;
  t: Dict["assistant"]["demo"];
}) {
  const { fmt } = numbers(lang);
  const [index, setIndex] = useState(0);
  const [undone, setUndone] = useState(false);
  const { key, bg, kcal } = talks[index];
  const talk = t[key];
  // Pitanje „koliko mi je ostalo" ništa ne upisuje, pa nema karticu.
  const entry = "title" in talk ? talk : null;
  const eaten = 1030 + (undone ? 0 : kcal);

  return (
    <div className="chat">
      <div className="chat-sum">
        <Icon name="flame" size={28} />
        <strong>{fmt(eaten)}</strong>
        <span>/ {fmt(goal)}</span>
        <KcalBar
          eaten={eaten}
          goal={goal}
          label={fill(t.eaten, fmt(eaten), fmt(goal))}
        />
      </div>

      <div className="chat-log" aria-live="polite" key={index}>
        <p className="bubble">
          <Icon name="mic" size={16} stroke={2.4} />
          {talk.ask}
        </p>
        {entry && (
          <div
            className="entry"
            style={{ background: bg }}
            data-undone={undone}
          >
            <span>
              <strong>{entry.title}</strong>
              <small>
                {undone ? t.undone : t.saved} · {entry.sub}
              </small>
            </span>
            <button
              type="button"
              aria-label={undone ? t.restore : t.undo}
              onClick={() => setUndone(!undone)}
            >
              <Icon name={undone ? "plus" : "undo"} stroke={2.4} />
            </button>
          </div>
        )}
        <p className="answer">{undone && entry ? entry.undone : talk.answer}</p>
      </div>

      <div className="chips" role="group" aria-label={t.examples}>
        {talks.map((item, i) => (
          <button
            key={item.key}
            type="button"
            aria-pressed={i === index}
            onClick={() => {
              setIndex(i);
              setUndone(false);
            }}
          >
            {t[item.key].short}
          </button>
        ))}
      </div>
    </div>
  );
}
