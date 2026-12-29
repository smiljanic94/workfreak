import qrcode from "qrcode-generator";

/** Mirna ivica oko koda, u poljima. Bez nje kamera teže nalazi kod. */
const quiet = 4;

/** QR kod kao jedna putanja za SVG. */
export function drawQr(text: string) {
  const code = qrcode(0, "M");
  code.addData(text, "Byte");
  code.make();
  const count = code.getModuleCount();
  let path = "";
  for (let row = 0; row < count; row++) {
    for (let column = 0; column < count; column++) {
      if (code.isDark(row, column)) {
        path += `M${column + quiet} ${row + quiet}h1v1h-1z`;
      }
    }
  }
  return { path, size: count + 2 * quiet };
}
