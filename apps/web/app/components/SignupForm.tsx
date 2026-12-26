"use client";

import { useState, type FormEvent } from "react";

import { serverUrl } from "./serverUrl";

const failed = "Prijava nije poslata. Proveri vezu i pokušaj ponovo.";

/** Prijava za rani pristup, dok aplikacije nema na App Store-u. Email ide pravo na server, bez posrednika. */
export function SignupForm({ id }: { id: string }) {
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
      const body = await response.json().catch(() => null);
      setError(body?.error?.message ?? failed);
    } catch {
      setError(failed);
    }
    setState("idle");
  }

  if (state === "done") {
    return (
      <p className="signup-done" role="status">
        Upisano. Poziv za rani pristup stiže na tvoj email.
      </p>
    );
  }

  // `post` čuva email van adrese stranice ako neko pošalje formular pre nego što se skripta učita.
  return (
    <form className="signup" method="post" onSubmit={submit}>
      <label htmlFor={id}>Ostavi email za rani pristup</label>
      <div className="signup-row">
        <input
          id={id}
          name="email"
          type="email"
          required
          maxLength={254}
          autoComplete="email"
          placeholder="ime@primer.rs"
          aria-invalid={error ? true : undefined}
          aria-describedby={`${id}-note`}
        />
        <button type="submit" className="button" disabled={state === "sending"}>
          {state === "sending" ? "Šaljem…" : "Prijavi me"}
        </button>
      </div>
      <p id={`${id}-note`} className="note" role={error ? "alert" : undefined}>
        {error ||
          "Aplikacija je besplatna, za iPhone, i uskoro stiže na App Store. Email koristimo samo za poziv i brišemo ga na zahtev."}
      </p>
    </form>
  );
}
