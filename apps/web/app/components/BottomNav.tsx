"use client";

import { useEffect, useState } from "react";

import { Icon, type IconName } from "./Icon";

const items: { id: string; icon: IconName; label: string }[] = [
  { id: "danas", icon: "home", label: "Danas" },
  { id: "obrok", icon: "meal", label: "Obrok" },
  { id: "trening", icon: "lift", label: "Trening" },
  { id: "raspored", icon: "calendar", label: "Raspored" },
];

/** Donja traka iz aplikacije kao navigacija sajta: četiri stranice i narandžasto dugme za asistenta. */
export function BottomNav() {
  const [active, setActive] = useState("danas");

  useEffect(() => {
    // Važi odeljak koji prelazi sredinu prozora.
    const observer = new IntersectionObserver(
      (entries) =>
        entries.forEach((e) => e.isIntersecting && setActive(e.target.id)),
      { rootMargin: "-50% 0px -50% 0px" }
    );
    [...items.map((i) => i.id), "asistent", "privatnost"].forEach((id) => {
      const section = document.getElementById(id);
      if (section) observer.observe(section);
    });
    return () => observer.disconnect();
  }, []);

  return (
    <nav className="bottom-nav" aria-label="Odeljci">
      {items.map((item) => (
        <a
          key={item.id}
          href={`#${item.id}`}
          aria-current={active === item.id ? "true" : undefined}
        >
          <Icon name={item.icon} />
          <span>{item.label}</span>
        </a>
      ))}
      <a
        className="nav-mic"
        href="#asistent"
        aria-label="Asistent"
        aria-current={active === "asistent" ? "true" : undefined}
      >
        <Icon name="mic" size={25} stroke={2.2} />
      </a>
    </nav>
  );
}
