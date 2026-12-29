"use client";

import { useState } from "react";

import type { Dict } from "../i18n";
import { fill, type Lang } from "../i18n/langs";
import { numbers } from "./format";
import { Icon } from "./Icon";

// Sati sna od ponedeljka do nedelje. Radnim danima je kratko, pa je prosek 6,2.
const sleep = [5.6, 5.4, 6.1, 5.3, 5.8, 7.9, 7.3];
const goal = 7;
const average = sleep.reduce((sum, h) => sum + h, 0) / sleep.length;
const longest = Math.max(...sleep);

/** Ponude istim redom kao u aplikaciji: prvo ono što je najviše kočilo. */
const offers = ["sleep", "training"] as const;

/** Pregled nedelje iz razgovora, kao `WeekCard.swift` u aplikaciji. */
export function WeekDemo({ lang, t }: { lang: Lang; t: Dict["week"]["demo"] }) {
  const { dec } = numbers(lang);
  const [offered, setOffered] = useState(0);
  const [agreed, setAgreed] = useState(false);
  const offer = offers[offered];
  const texts = { sleep: fill(t.sleep, dec(6.5)), training: t.training };

  return (
    <div className="chat">
      <div className="week">
        <div className="week-deal">
          <Icon name="check" size={18} stroke={2.6} />
          <span>
            <strong>{t.kept}</strong>
            <small>{t.last}</small>
          </span>
        </div>

        <div className="week-finding">
          <small>{t.title}</small>
          <h3>{fill(t.finding, dec(average))}</h3>
          <div className="week-days" aria-hidden="true">
            {sleep.map((hours, i) => (
              <span key={i} data-short={hours < goal}>
                <i style={{ height: `${(hours / longest) * 100}%` }} />
                {t.days[i]}
              </span>
            ))}
            <b style={{ bottom: `calc(20px + 72px * ${goal / longest})` }} />
          </div>
        </div>

        <div className="week-offer" aria-live="polite">
          <small>{agreed ? t.when[offer] : t.next}</small>
          {/* Obe ponude stoje na istom mestu, da kartica ne skače kad se menjaju. */}
          <div>
            {offers.map((id) => (
              <strong key={id} data-shown={id === offer}>
                {texts[id]}
              </strong>
            ))}
          </div>
        </div>

        <div className="week-actions">
          {agreed ? (
            <span className="week-agreed">
              <Icon name="check" size={18} stroke={2.6} />
              {t.agreed}
            </span>
          ) : (
            <button
              type="button"
              className="button"
              onClick={() => setAgreed(true)}
            >
              {t.accept}
            </button>
          )}
          <button
            type="button"
            className="button quiet"
            onClick={() =>
              agreed
                ? setAgreed(false)
                : setOffered((offered + 1) % offers.length)
            }
          >
            {agreed ? t.undo : t.other}
          </button>
        </div>
      </div>
    </div>
  );
}
