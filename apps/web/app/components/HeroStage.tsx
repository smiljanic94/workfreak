"use client";

import {
  useEffect,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
} from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { numbers } from "./format";
import { Icon, type IconName } from "./Icon";
import { HeroWatch } from "./WatchDemo";
import { HeroWidgets } from "./WidgetDemo";

const eatenBefore = 1030;
const proteinBefore = 84;
const goal = 2200;

const talks = [
  { key: "burek", kcal: 720, protein: 26, icon: "meal" },
  { key: "left", kcal: 0, protein: 0, icon: "meal" },
  { key: "squat", kcal: 0, protein: 0, icon: "lift" },
  { key: "beer", kcal: 420, protein: 0, icon: "meal" },
] as const;

/** Predstava posle izgovorenih reči: poslato, kartica, odgovor, pa ponuda drugih poruka. */
const after = { sent: 1, card: 2, answer: 3, end: 4 };

/**
 * Telefon, vidžeti i sat na vrhu strane. Ekran Danas je slika, a radi samo dugme asistenta:
 * strana se podigne kao u ContentView.swift i ispod nje se vidi razgovor. Prvi put krene samo.
 */
export function HeroStage({
  lang,
  t,
  talk,
  widgets,
  watch,
  names,
}: {
  lang: Lang;
  t: Dict["today"];
  talk: Dict["assistant"]["demo"];
  widgets: Dict["widgets"]["demo"];
  watch: Dict["watch"]["demo"];
  names: Dict["training"]["demo"];
}) {
  const { fmt } = numbers(lang);
  const phone = useRef<HTMLDivElement>(null);
  const [open, setOpen] = useState(false);
  const [index, setIndex] = useState(0);
  const [step, setStep] = useState(0);
  const [deleted, setDeleted] = useState(false);
  /** Predstava ide sama dok posetilac ne dodirne telefon. */
  const [auto, setAuto] = useState(false);

  const { key, kcal, protein, icon } = talks[index];
  const said = talk[key];
  // Pitanje „koliko mi je ostalo" ništa ne upisuje, pa nema karticu.
  const entry = "title" in said ? said : null;
  const words = said.ask.split(" ");
  const done = step - words.length;
  const logged = done >= after.card && !deleted;
  const eaten = eatenBefore + (logged ? kcal : 0);
  const proteins = proteinBefore + (logged ? protein : 0);

  function play(next: number, byHand: boolean) {
    const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
    const length = talk[talks[next].key].ask.split(" ").length;
    setIndex(next);
    setDeleted(false);
    setStep(still ? length + after.end : 0);
    setAuto(!byHand);
    setOpen(true);
  }

  function close() {
    setAuto(false);
    setOpen(false);
  }

  const start = useRef(play);
  useEffect(() => {
    start.current = play;
  });

  // Sama krene jednom, kad je telefon na ekranu, i nikad uz Reduce Motion.
  const touched = useRef(false);
  useEffect(() => {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    let timer: ReturnType<typeof setTimeout>;
    const observer = new IntersectionObserver(
      ([seen]) => {
        clearTimeout(timer);
        if (!seen.isIntersecting) return;
        timer = setTimeout(() => {
          observer.disconnect();
          if (!touched.current) start.current(0, false);
        }, 1800);
      },
      { threshold: 0.6 }
    );
    if (phone.current) observer.observe(phone.current);
    return () => {
      clearTimeout(timer);
      observer.disconnect();
    };
  }, []);

  useEffect(() => {
    if (!open) return;
    if (done >= after.end) {
      if (!auto) return;
      // Na kraju se strana spusti, pa se na njoj vidi novi zbir.
      const timer = setTimeout(close, 3200);
      return () => clearTimeout(timer);
    }
    const wait =
      step === 0
        ? 1000
        : done < 0
          ? 150
          : done === 0
            ? 600
            : done === after.sent
              ? 1000
              : done === after.card
                ? 500
                : said.answer.split(" ").length * 55 + 500;
    const timer = setTimeout(
      () => setStep(done === after.sent && !entry ? step + 2 : step + 1),
      wait
    );
    return () => clearTimeout(timer);
  }, [open, auto, step, done, entry, said]);

  const left = goal - eaten;
  const listening = open && done < after.sent;

  return (
    <div className="hero-stage">
      <div className="hero-side" aria-hidden="true" inert>
        <HeroWidgets
          lang={lang}
          t={widgets}
          exercise={names.squat}
          eaten={eaten}
          protein={proteins}
        />
        <HeroWatch t={watch} names={names} />
      </div>

      <div className="hp" ref={phone} role="group" aria-label={t.label}>
        <div className="hp-screen" data-open={open}>
          <div className="hp-talk" inert={!open}>
            <div
              className="hp-log"
              aria-live={auto ? "off" : "polite"}
              key={index}
            >
              {step > 0 && (
                <p className="hp-said" data-sent={done >= after.sent}>
                  {words.slice(0, step).join(" ")}
                </p>
              )}
              {done === after.sent && (
                <p className="hp-dots" aria-hidden="true">
                  <i />
                  <i />
                  <i />
                </p>
              )}
              {done >= after.card && entry && (
                <div className="hp-entry" data-deleted={deleted}>
                  <span className="hp-round">
                    <Icon name={icon} />
                  </span>
                  <span>
                    <strong>{entry.title}</strong>
                    <small>{entry.sub}</small>
                  </span>
                  <button
                    type="button"
                    className="hp-round"
                    aria-label={deleted ? talk.restore : talk.undo}
                    onClick={() => {
                      touched.current = true;
                      setAuto(false);
                      setDeleted(!deleted);
                    }}
                  >
                    <Icon name={deleted ? "undo" : "trash"} stroke={2.2} />
                  </button>
                  {kcal > 0 && (
                    <em>
                      <Icon name="flame" stroke={2.2} />
                      {fill(t.left, fmt(left))}
                    </em>
                  )}
                </div>
              )}
              {done >= after.answer && (
                <p className="hp-answer">
                  {deleted && entry ? (
                    entry.undone
                  ) : (
                    <Words text={said.answer} />
                  )}
                </p>
              )}
            </div>
            {done >= after.end && !auto && (
              <div className="hp-chips" role="group" aria-label={talk.examples}>
                {talks.map(
                  (item, i) =>
                    i !== index && (
                      <button
                        key={item.key}
                        type="button"
                        onClick={() => play(i, true)}
                      >
                        {talk[item.key].short}
                      </button>
                    )
                )}
              </div>
            )}
          </div>

          <div className="hp-page" aria-hidden="true">
            <Today
              t={t}
              names={widgets}
              eaten={fmt(eaten)}
              goal={fmt(goal)}
              left={fmt(left)}
              protein={proteins}
              steps={[fmt(6420), fmt(7000)]}
              weight={numbers(lang).dec(84.6)}
              sleep={numbers(lang).dec(7.6)}
            />
            {/* Deo strane koji viri: dodir je spušta, kao u aplikaciji. Tastaturom se zatvara na X. */}
            <span className="hp-handle" onClick={open ? close : undefined} />
          </div>

          <div className="hp-status" aria-hidden="true">
            <span>9:41</span>
            <i />
            <svg viewBox="0 0 62 14" fill="currentColor">
              <rect y="8" width="3.4" height="5" rx="1" />
              <rect x="5" y="5.5" width="3.4" height="7.5" rx="1" />
              <rect x="10" y="3" width="3.4" height="10" rx="1" />
              <rect x="15" y=".5" width="3.4" height="12.5" rx="1" />
              <rect x="33" y="1" width="25" height="11.5" rx="3.6" />
            </svg>
          </div>

          <div className="hp-bar">
            <div className="hp-nav" aria-hidden="true">
              {(["home", "calendar", "meal", "lift"] as const).map((name) => (
                <span key={name}>
                  <Icon name={name} />
                </span>
              ))}
            </div>
            <div className="hp-voice" inert={!open}>
              <button
                type="button"
                aria-label={t.close}
                onClick={() => {
                  touched.current = true;
                  close();
                }}
              >
                <Icon name="close" stroke={2.4} />
              </button>
              <Wave on={listening} />
            </div>
            <button
              type="button"
              className="hp-ai"
              aria-label={open ? t.again : t.open}
              data-idle={!open}
              data-listening={listening}
              onClick={() => {
                touched.current = true;
                play(open ? (index + 1) % talks.length : 0, true);
              }}
            >
              <Icon
                name={!open ? "spark" : done === 0 ? "up" : "mic"}
                stroke={2.2}
              />
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

/** Odgovor se ispisuje reč po reč, a mesto za ceo tekst je zauzeto od početka. */
function Words({ text }: { text: string }) {
  return text.split(" ").map((word, i) => (
    <span key={i} style={{ "--i": i } as CSSProperties}>
      {word}{" "}
    </span>
  ));
}

const bars = Array.from({ length: 22 }, (_, i) => ({
  // Sredina talasa je viša od krajeva, a svaki stubić ima svoj ritam.
  "--h": (0.35 + 0.65 * Math.sin((i / 21) * Math.PI)).toFixed(2),
  "--d": `${0.5 + (i % 5) * 0.11}s`,
}));

function Wave({ on }: { on: boolean }) {
  return (
    <span className="hp-wave" data-on={on} aria-hidden="true">
      {bars.map((style, i) => (
        <i key={i} style={style as CSSProperties} />
      ))}
    </span>
  );
}

/** Ekran Danas sa platna. Slika, bez dugmadi. */
function Today({
  t,
  names,
  eaten,
  goal,
  left,
  protein,
  steps,
  weight,
  sleep,
}: {
  t: Dict["today"];
  names: Dict["widgets"]["demo"];
  eaten: string;
  goal: string;
  left: string;
  protein: number;
  steps: [string, string];
  weight: string;
  sleep: string;
}) {
  const tiles: [IconName, string, string][] = [
    ["scale", weight, "var(--sky)"],
    ["heart", "62", "#fff"],
    ["moon", `${sleep} h`, "var(--sage)"],
    ["walk", t.yes, "var(--butter)"],
  ];
  return (
    <>
      <div className="hp-head">
        <strong>
          <Icon name="home" stroke={2.2} /> {t.title}
        </strong>
        <span>
          <Icon name="person" stroke={2} />
        </span>
      </div>

      <div className="hp-kcal">
        <div className="hp-eaten">
          <Icon name="flame" />
          <strong>{eaten}</strong> / {goal}
        </div>
        <p>{fill(t.left, left)}</p>
        <div className="hp-burn">
          <Icon name="bolt" />
          <strong>416</strong> {t.burned}
          <b>
            <Icon name="steps" stroke={2.2} /> 320
          </b>
          <b>
            <Icon name="lift" stroke={2.2} /> 96
          </b>
        </div>
        <div className="hp-pair">
          <span>
            <Icon name="egg" />
            <strong>{protein}</strong> / 160 g
          </span>
          <span>
            <Icon name="steps" />
            <strong>{steps[0]}</strong> / {steps[1]}
          </span>
        </div>
      </div>

      <div className="hp-tiles">
        {tiles.map(([icon, value, bg]) => (
          <span key={icon} style={{ background: bg }}>
            <Icon name={icon} />
            <strong>{value}</strong>
          </span>
        ))}
      </div>

      <div className="hp-habits">
        <Habit
          icon="glass"
          tint="var(--butter)"
          value="0 / 2"
          name={names.drink}
        >
          {["ok", "ok", "ok", "ok", "", "", ""].map((mark, i) => (
            <i key={i} data-mark={mark} />
          ))}
        </Habit>
        <Habit
          icon="stretch"
          tint="var(--sage)"
          value="1 / 3"
          name={names.stretch}
        >
          {["ok", "", ""].map((mark, i) => (
            <i key={i} data-mark={mark} data-wide="true" />
          ))}
        </Habit>
        <Habit
          icon="bed"
          tint="var(--lilac)"
          value="23:20"
          name={names.bedtime}
        >
          {["ok", "miss", "ok", "", "", "", ""].map((mark, i) => (
            <i key={i} data-mark={mark} />
          ))}
        </Habit>
      </div>

      <div className="hp-tip">
        <span>
          <Icon name="spark" stroke={2.4} /> {t.lunch}
        </span>
        <strong>{t.meal.name}</strong>
        <small>{fill(t.meta, 610, 52)}</small>
        <p>{t.meal.why}</p>
      </div>
    </>
  );
}

function Habit({
  icon,
  tint,
  value,
  name,
  children,
}: {
  icon: IconName;
  tint: string;
  value: string;
  name: string;
  children: ReactNode;
}) {
  return (
    <span>
      <strong>
        <span className="hp-tint" style={{ background: tint }}>
          <Icon name={icon} stroke={2} />
        </span>
        {value}
      </strong>
      <small>{name}</small>
      <span className="hp-marks">{children}</span>
    </span>
  );
}
