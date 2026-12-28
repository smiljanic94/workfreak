"use client";

import { useEffect, useRef } from "react";

import { figures, type FigureName } from "./figures";

/** Animirana figura. Uz „Reduce Motion" stoji, jer CSS ne može da zaustavi SMIL. */
export function Figure({
  name,
  label,
  still = false,
}: {
  name: FigureName;
  /** Bez opisa je ukras, jer naziv vežbe već piše pored. */
  label?: string;
  still?: boolean;
}) {
  const ref = useRef<SVGSVGElement>(null);

  useEffect(() => {
    const query = window.matchMedia("(prefers-reduced-motion: reduce)");
    const apply = () => {
      if (still || query.matches) ref.current?.pauseAnimations();
      else ref.current?.unpauseAnimations();
    };
    apply();
    query.addEventListener("change", apply);
    return () => query.removeEventListener("change", apply);
  }, [name, still]);

  return (
    <svg
      key={name}
      ref={ref}
      className="figure"
      viewBox="30 28 140 138"
      role={label ? "img" : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
      dangerouslySetInnerHTML={{ __html: figures[name] }}
    />
  );
}
