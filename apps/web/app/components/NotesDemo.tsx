"use client";

import { useState } from "react";

import { Icon, type IconName } from "./Icon";

type Note = { id: string; text: string; icon: IconName; bg: string };

/** Boje po vrsti beleške, iste kao u Nalogu u aplikaciji. */
const notes: Note[] = [
  { id: "jutro", text: "Trenira ujutru", icon: "clock", bg: "var(--lilac)" },
  { id: "koleno", text: "Čuva levo koleno", icon: "heart", bg: "var(--sky)" },
  { id: "bucice", text: "Ima bučice", icon: "lift", bg: "var(--sage)" },
  { id: "riba", text: "Ne jede ribu", icon: "meal", bg: "var(--peach)" },
];
const offered = notes[3];

export function NotesDemo() {
  const [known, setKnown] = useState(["jutro", "koleno", "bucice"]);
  const [removed, setRemoved] = useState<string | null>(null);
  // Ponuda je predlog samo dok je korisnik prvi put ne doda.
  const [answered, setAnswered] = useState(false);
  const saved = known.includes(offered.id);

  function add(id: string) {
    setKnown([...known, id]);
    if (id === offered.id) setAnswered(true);
    if (id === removed) setRemoved(null);
  }

  function remove(id: string) {
    setKnown(known.filter((k) => k !== id));
    setRemoved(id);
  }

  return (
    <div className="chat">
      <div className="chat-log">
        <p className="bubble">
          <Icon name="mic" size={16} stroke={2.4} />
          Nikad ne jedem ribu. Šta da večeram?
        </p>
        <p className="answer">
          Omlet sa sirom i salata. Brzo je gotovo i ima dosta proteina.
        </p>
        <div
          className="entry offer"
          data-state={saved ? "saved" : answered ? "deleted" : "draft"}
        >
          <span>
            <strong>{offered.text}</strong>
            <small aria-live="polite">
              {saved
                ? "asistent zna"
                : answered
                  ? "obrisano iz pamćenja"
                  : "opisuje te · da zapamtim?"}
            </small>
          </span>
          <button
            type="button"
            aria-label={
              saved
                ? "Obriši belešku"
                : answered
                  ? "Vrati belešku"
                  : "Zapamti belešku"
            }
            onClick={() => (saved ? remove(offered.id) : add(offered.id))}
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
          <h3>Asistent zna</h3>
          <span className="known-count">{known.length}</span>
          {removed && (
            <button
              type="button"
              className="round"
              aria-label="Vrati obrisanu belešku"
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
                  aria-label={`Obriši belešku: ${note.text}`}
                  onClick={() => remove(id)}
                >
                  <Icon name={note.icon} size={16} stroke={2.2} />
                  {note.text}
                </button>
              </li>
            );
          })}
        </ul>
        <small>Dodir na belešku je briše.</small>
      </div>
    </div>
  );
}
