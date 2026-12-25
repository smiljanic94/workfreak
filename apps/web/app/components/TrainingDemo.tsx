"use client";

import { useEffect, useRef, useState } from "react";

import { figures, type FigureName } from "./figures";
import { Icon } from "./Icon";

type Exercise = {
  name: string;
  figure: FigureName;
  plan: string;
  load: string;
  sets: number;
  gear: string;
};
type Slot = { options: [Exercise, Exercise]; why: string };

// Vežbe, zamene i razlozi su iz plana „Donji deo" u aplikaciji.
const slots: Slot[] = [
  {
    options: [
      {
        name: "Čučanj sa šipkom",
        figure: "squat",
        plan: "4 × 5",
        load: "100 kg",
        sets: 4,
        gear: "šipka i stalak",
      },
      {
        name: "Prednji čučanj",
        figure: "frontsquat",
        plan: "4 × 8",
        load: "70 kg",
        sets: 4,
        gear: "šipka i stalak",
      },
    ],
    why: "Isti pokret, a manje opterećuje donja leđa pred mrtvo dizanje.",
  },
  {
    options: [
      {
        name: "Rumunsko mrtvo dizanje",
        figure: "rdl",
        plan: "4 × 6–8",
        load: "90 kg",
        sets: 4,
        gear: "šipka",
      },
      {
        name: "Mrtvo dizanje, trap šipka",
        figure: "trapbar",
        plan: "4 × 5",
        load: "120 kg",
        sets: 4,
        gear: "trap šipka",
      },
    ],
    why: "Isti zadnji lanac, a lakši položaj za leđa.",
  },
  {
    options: [
      {
        name: "Bugarski čučanj",
        figure: "bulgarian",
        plan: "3 × 8",
        load: "2 × 16 kg",
        sets: 3,
        gear: "bučice i klupa",
      },
      {
        name: "Hodajući iskoraci",
        figure: "lunge",
        plan: "3 × 12",
        load: "2 × 14 kg",
        sets: 3,
        gear: "bučice",
      },
    ],
    why: "Noga i dalje radi sama, a ne treba ti klupa.",
  },
];

export function TrainingDemo() {
  const [active, setActive] = useState(0);
  const [swapped, setSwapped] = useState([false, false, false]);
  const [done, setDone] = useState([2, 0, 0]);
  const slot = slots[active];
  const isSwapped = swapped[active];
  const exercise = slot.options[isSwapped ? 1 : 0];
  const update = <T,>(list: T[], value: T) =>
    list.map((old, i) => (i === active ? value : old));

  return (
    <div className="training">
      <div className="stage">
        <Figure name={exercise.figure} label={exercise.name} />
        <strong>{exercise.name}</strong>
        <span>{exercise.gear}</span>
      </div>

      <div className="training-side">
        <div className="training-tabs" role="group" aria-label="Vežbe">
          {slots.map((s, i) => {
            const e = s.options[swapped[i] ? 1 : 0];
            return (
              <button
                key={i}
                type="button"
                aria-pressed={i === active}
                onClick={() => setActive(i)}
              >
                <strong>{e.name}</strong>
                <span>
                  {done[i]} od {e.sets}
                </span>
              </button>
            );
          })}
        </div>

        <div className="training-card">
          <div aria-live="polite">
            <strong className="big">
              {exercise.plan} · {exercise.load}
            </strong>
            <span className="muted">plan za danas</span>
          </div>
          <div className="sets" role="group" aria-label="Urađene serije">
            {Array.from({ length: exercise.sets }, (_, i) => {
              const on = i < done[active];
              return (
                <button
                  key={i}
                  type="button"
                  aria-pressed={on}
                  aria-label={`Serija ${i + 1}`}
                  onClick={() =>
                    setDone(
                      update(done, on && i === done[active] - 1 ? i : i + 1)
                    )
                  }
                >
                  {on ? <Icon name="check" size={20} stroke={2.6} /> : i + 1}
                </button>
              );
            })}
          </div>
          <button
            type="button"
            className="swap"
            onClick={() => setSwapped(update(swapped, !isSwapped))}
          >
            <Icon name="swap" size={20} stroke={2.2} />
            {isSwapped ? "Vrati vežbu iz plana" : "Sprava je zauzeta"}
          </button>
          <p className="swap-why">
            {isSwapped
              ? slot.why
              : `Zamena: ${slot.options[1].name.toLowerCase()}, ${slot.options[1].gear}.`}
          </p>
        </div>
      </div>
    </div>
  );
}

/** Animirana figura. Uz „Reduce Motion" stoji, jer CSS ne može da zaustavi SMIL. */
function Figure({ name, label }: { name: FigureName; label: string }) {
  const ref = useRef<SVGSVGElement>(null);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const apply = () => {
      if (query.matches) ref.current?.pauseAnimations();
      else ref.current?.unpauseAnimations();
    };
    apply();
    query.addEventListener("change", apply);
    return () => query.removeEventListener("change", apply);
  }, [name]);

  return (
    <svg
      key={name}
      ref={ref}
      className="figure"
      viewBox="30 28 140 138"
      role="img"
      aria-label={`Animacija: ${label}`}
      dangerouslySetInnerHTML={{ __html: figures[name] }}
    />
  );
}
