"use client";

import { useEffect, useId, useState } from "react";
import { flushSync } from "react-dom";

import type { Dict } from "../i18n";
import { drawQr } from "./qr";

/** Oblik ključa. Isti uslov je u aplikaciji, u AssistantCompany.swift. */
const looksLikeKey = /^sk-[A-Za-z0-9_-]{20,300}$/;
const isAdmin = /^sk-(ant-admin|admin-)/;

/**
 * Pretvara API ključ u QR kod za telefon. Ključ živi samo u memoriji ove strane: ne šalje se, ne pamti i ne ide u adresu.
 * Zato polje nije u formularu i nema ime, a next.config.ts ovoj strani zabranjuje svako slanje.
 */
export function KeyCode({ t }: { t: Dict["key"] }) {
  const id = useId();
  const [typed, setTyped] = useState("");

  // Povratak na stranu iz istorije ne sme da pokaže stari ključ.
  useEffect(() => {
    const clear = () => flushSync(() => setTyped(""));
    window.addEventListener("pagehide", clear);
    return () => window.removeEventListener("pagehide", clear);
  }, []);

  const key = typed.trim();
  const admin = isAdmin.test(key);
  const valid = !admin && looksLikeKey.test(key);
  const problem = admin ? t.admin : key && !valid ? t.bad : "";
  const company = key.startsWith("sk-ant-") ? "anthropic" : "openai";
  const code = valid ? drawQr(`workfreak-key:1:${company}:${key}`) : null;

  return (
    <div className="key-tool">
      <div className="key-entry">
        <label htmlFor={id}>{t.label}</label>
        {/* Običan tekst skriven stilom: polje za lozinku bi ponudilo da pregledač sačuva ključ. */}
        <input
          id={id}
          type="text"
          value={typed}
          onChange={(event) => setTyped(event.target.value)}
          placeholder="sk-…"
          autoComplete="off"
          autoCapitalize="none"
          autoCorrect="off"
          spellCheck={false}
          aria-invalid={problem ? true : undefined}
          aria-describedby={`${id}-note`}
        />
        <p
          id={`${id}-note`}
          className="note"
          role={problem ? "alert" : undefined}
        >
          {problem || t.note}
        </p>
        <ol>
          {t.steps.map((step) => (
            <li key={step}>{step}</li>
          ))}
        </ol>
      </div>
      <div className="card key-code">
        {code ? (
          <>
            <svg
              role="img"
              aria-label={t.code}
              viewBox={`0 0 ${code.size} ${code.size}`}
              shapeRendering="crispEdges"
            >
              <path d={code.path} fill="#000" />
            </svg>
            <p>{t.warning}</p>
            <button
              type="button"
              className="button"
              onClick={() => setTyped("")}
            >
              {t.clear}
            </button>
          </>
        ) : (
          <p className="muted">{t.empty}</p>
        )}
      </div>
    </div>
  );
}
