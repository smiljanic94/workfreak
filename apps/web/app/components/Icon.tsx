/** Ikonice sa platna: jedna linija, 24 × 24. */
const paths = {
  home: "M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1z",
  calendar:
    "M7 5h10a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3zM8 3v4M16 3v4M4 10h16",
  meal: "M5 3v5a2 2 0 0 0 4 0V3M7 3v18M17 21V3c-2.2 1.8-3.5 5-3.5 9H17",
  lift: "M3 12h18M6 8v8M18 8v8M9 6v12M15 6v12",
  mic: "M12 3a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5 11a7 7 0 0 0 14 0M12 18v3",
  flame:
    "M12 3c1 3.5 4.5 5 4.5 9.5a4.5 4.5 0 0 1-9 0c0-2 1-3.5 2-4.5.2 1.8 1 2.8 2 3C11.5 8 11 6 12 3z",
  bolt: "M13 3L5 13h6l-1 8 8-10h-6z",
  egg: "M12 3c3.3 0 6 5 6 10a6 6 0 0 1-12 0c0-5 2.7-10 6-10z",
  steps:
    "M8 4.5a2.5 4 0 1 0 .01 0M8 14.5a1.5 1.5 0 1 0 .01 0M16 7.5a2.5 4 0 1 0 .01 0M16 17.5a1.5 1.5 0 1 0 .01 0",
  scale:
    "M8 4h8a4 4 0 0 1 4 4v8a4 4 0 0 1-4 4H8a4 4 0 0 1-4-4V8a4 4 0 0 1 4-4zM8.5 10a5 5 0 0 1 7 0M12 9.5l1.5 2",
  heart: "M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z",
  moon: "M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z",
  walk: "M13 3.5a1.5 1.5 0 1 0 .01 0M13 8l-3 3.5 3 2.5.5 6M10.5 12l-2 7.5M13.5 9l2.5 2.5 2.5.5",
  spark: "M12 3l2 6.5L20.5 12 14 14.5 12 21l-2-6.5L3.5 12 10 9.5z",
  refresh:
    "M4 12a8 8 0 0 1 13.7-5.6L20 8.5M20 4v4.5h-4.5M20 12a8 8 0 0 1-13.7 5.6L4 15.5M4 20v-4.5h4.5",
  swap: "M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4",
  undo: "M9 6L4 11l5 5M4 11h10a5 5 0 0 1 0 10h-3",
  clock: "M12 4a8 8 0 1 0 .01 0M12 8v4.5l3 2",
  trash: "M5 7h14M9.5 7V4.5h5V7M7 7l.8 12.5h8.4L17 7M10.5 11v5M13.5 11v5",
  globe:
    "M12 4a8 8 0 1 0 .01 0M4 12h16M12 4c2.4 2.2 3.5 5 3.5 8s-1.1 5.8-3.5 8M12 4c-2.4 2.2-3.5 5-3.5 8s1.1 5.8 3.5 8",
  close: "M6 6l12 12M18 6L6 18",
  check: "M5 12.5l4.5 4.5L19 7.5",
  plus: "M12 5v14M5 12h14",
  minus: "M5 12h14",
  code: "M8.5 7L3.5 12l5 5M15.5 7l5 5-5 5",
  phone:
    "M9 3h6a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM11 18h2",
  camera: "M4 8h3l2-3h6l2 3h3v11H4zM12 9.5a3.5 3.5 0 1 0 .01 0",
  glass: "M8 4h8l-.6 5a3.4 3.4 0 0 1-6.8 0zM12 12.5V19M9 20h6",
  stretch:
    "M12 3.5a1.5 1.5 0 1 0 .01 0M5 9l7 1.5L19 9M12 10.5V15l-3.5 5.5M12 15l3.5 5.5",
  bed: "M3 19V6M3 15h18v4M21 15v-2.5a3 3 0 0 0-3-3h-7V15",
  pause: "M9 6v12M15 6v12",
  skip: "M5 6l7 6-7 6M12 6l7 6-7 6",
  person: "M12 4a4 4 0 1 0 .01 0M4.5 20.5a7.5 7.5 0 0 1 15 0",
  up: "M12 19.5V5M5.5 11.5L12 5l6.5 6.5",
  star: "M12 3.5l2.6 5.4 5.9.8-4.3 4.1 1 5.9L12 16.9l-5.2 2.8 1-5.9-4.3-4.1 5.9-.8z",
  lock: "M7 11h10a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1zM8.5 11V8a3.5 3.5 0 0 1 7 0v3",
} as const;

export type IconName = keyof typeof paths;

export function Icon({
  name,
  size = 22,
  stroke = 1.8,
}: {
  name: IconName;
  size?: number;
  stroke?: number;
}) {
  return (
    <svg
      aria-hidden="true"
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth={stroke}
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      <path d={paths[name]} />
    </svg>
  );
}
