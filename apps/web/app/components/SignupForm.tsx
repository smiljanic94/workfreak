"use client";

import { useState, type FormEvent } from "react";

import type { Dict } from "../i18n";
import { serverUrl } from "./serverUrl";

/** Prijava za rani pristup, dok aplikacije nema na App Store-u. Email ide pravo na server, bez posrednika. */
export function SignupForm({
  id,
  t,
  policy,
}: {
  id: string;
  t: Dict["signup"];
  policy: { href: string; label: string };
}) {
  const [state, setState] = useState<"idle" | "sending" | "done">("idle");
  const [error, setError] = useState("");

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (state === "sending") return;
    const email = new FormData(event.currentTarget).get("email");
    setState("sending");
    setError("");
    try {
      // Telo bez content-type zaglavlja je običan tekst, pa pregledač ne šalje dodatni OPTIONS zahtev.
      const response = await fetch(`${serverUrl}/v1/waitlist`, {
        method: "POST",
        body: JSON.stringify({ email }),
        signal: AbortSignal.timeout(15_000),
      });
      if (response.ok) {
        setState("done");
        return;
      }
      // Server poruke piše na srpskom, pa se ovde bira tekst po kodu odgovora.
      setError(
        response.status === 400
          ? t.badEmail
          : response.status === 429
            ? t.tooMany
            : t.failed
      );
    } catch {
      setError(t.failed);
    }
    setState("idle");
  }

  if (state === "done") {
    return (
      <p className="signup-done" role="status">
        {t.done}
      </p>
    );
  }

  // `post` čuva email van adrese stranice ako neko pošalje formular pre nego što se skripta učita.
  return (
    <form className="signup" method="post" onSubmit={submit}>
      <label htmlFor={id}>{t.label}</label>
      <div className="signup-row">
        <input
          id={id}
          name="email"
          type="email"
          required
          maxLength={254}
          autoComplete="email"
          placeholder={t.placeholder}
          aria-invalid={error ? true : undefined}
          aria-describedby={`${id}-note`}
        />
        <button type="submit" className="button" disabled={state === "sending"}>
          {state === "sending" ? t.sending : t.submit}
        </button>
      </div>
      <p id={`${id}-note`} className="note" role={error ? "alert" : undefined}>
        {error || t.note}
      </p>
      <a className="note" href={policy.href}>
        {policy.label}
      </a>
    </form>
  );
}
