"use client";

import { useState } from "react";

import type { Dict } from "../i18n";
import { fill } from "../i18n/langs";
import { Icon, type IconName } from "./Icon";

type NoteId = "morning" | "knee" | "dumbbells" | "fish";
type Note = { id: NoteId; icon: IconName; bg: string };

/** Boje po vrsti beleške, iste kao u Nalogu u aplikaciji. */
const notes: Note[] = [
  { id: "morning", icon: "clock", bg: "var(--lilac)" },
  { id: "knee", icon: "heart", bg: "var(--sky)" },
  { id: "dumbbells", icon: "lift", bg: "var(--sage)" },
  { id: "fish", icon: "meal", bg: "var(--peach)" },
];
const offered: NoteId = "fish";

export function NotesDemo({ t }: { t: Dict["notes"]["demo"] }) {
  const [known, setKnown] = useState<NoteId[]>([
    "morning",
    "knee",
    "dumbbells",
  ]);
  const [removed, setRemoved] = useState<NoteId | null>(null);
  // Ponuda je predlog samo dok je korisnik prvi put ne doda.
  const [answered, setAnswered] = useState(false);
  const saved = known.includes(offered);

  function add(id: NoteId) {
    setKnown([...known, id]);
    if (id === offered) setAnswered(true);
    if (id === removed) setRemoved(null);
  }

  function remove(id: NoteId) {
    setKnown(known.filter((k) => k !== id));
    setRemoved(id);
  }

  return (
    <div className="chat">
      <div className="chat-log">
        <p className="bubble">
          <Icon name="mic" size={16} stroke={2.4} />
          {t.ask}
        </p>
        <p className="answer">{t.answer}</p>
        <div
          className="entry offer"
          data-state={saved ? "saved" : answered ? "deleted" : "draft"}
        >
          <span>
            <strong>{t[offered]}</strong>
            <small aria-live="polite">
              {saved ? t.saved : answered ? t.deleted : t.draft}
            </small>
          </span>
          <button
            type="button"
            aria-label={saved ? t.remove : answered ? t.restore : t.add}
            onClick={() => (saved ? remove(offered) : add(offered))}
          >
            <Icon
              name={saved ? "trash" : answered ? "undo" : "plus"}
              stroke={2.2}
            />
          </button>
        </div>
      </div>

      <div className="known">
        <div className="known-head">
          <span className="known-mark">
            <Icon name="spark" size={18} />
          </span>
          <h3>{t.title}</h3>
          <span className="known-count">{known.length}</span>
          {removed && (
            <button
              type="button"
              className="round"
              aria-label={t.undo}
              onClick={() => add(removed)}
            >
              <Icon name="undo" size={18} stroke={2.2} />
            </button>
          )}
        </div>
        <ul>
          {known.map((id) => {
            const note = notes.find((n) => n.id === id)!;
            return (
              <li key={id}>
                <button
                  type="button"
                  style={{ background: note.bg }}
                  aria-label={fill(t.removeOne, t[id])}
                  onClick={() => remove(id)}
                >
                  <Icon name={note.icon} size={16} stroke={2.2} />
                  {t[id]}
                </button>
              </li>
            );
          })}
        </ul>
        <small>{t.hint}</small>
      </div>
    </div>
  );
}
