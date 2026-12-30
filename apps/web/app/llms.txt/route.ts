import { appStoreUrl, sourceUrl } from "../components/links";
import { langInfo, langPath, langs } from "../i18n/langs";
import { supportEmail } from "../legal";
import { siteUrl } from "../meta";

export const dynamic = "force-static";

/** Kratak opis sajta za AI alate, po dogovoru sa llmstxt.org. Menja se kad i ono što aplikacija ume. */
const text = `# Workfreak

> Workfreak is a free, open source iPhone and Apple Watch app for meals, workouts, sleep, habits and free time. There is no account: the log is stored on the phone.

- Status: ${appStoreUrl ? `on the App Store at ${appStoreUrl}` : "coming soon to the App Store. The home page has an early access form."}
- Price: free, with no in-app purchases. MIT license.
- Needs iOS 17 or later. The watch app needs watchOS 10 or later.
- App languages: English, German, Spanish, French and Serbian.
- For people aged 18 and over. It is not a medical device, and its numbers are estimates.

## What it does

- Meals: type a meal, repeat an earlier one, or let the assistant estimate it from a photo. The person can correct the estimate before saving.
- Workouts: every exercise has an animation, last time's numbers and a swap for when the equipment is taken. Sets can be logged on Apple Watch.
- Schedule: shows free slots between the meetings in the phone's calendar.
- Goals: a daily calorie and protein plan for losing weight or keeping it.
- Habits and a weekly review: up to three habits, and one thing to work on each week.
- Apple Health: reads steps, energy burned, workouts, weight, sleep and heart rate, if the person allows it.

## AI and privacy

- The assistant is optional. It needs the person's own API key from Anthropic or OpenAI, or an invite code.
- With an own key, messages go straight from the phone to that company. With an invite code, they pass through the Workfreak server, which does not store them.
- Nothing goes to an AI company before the person agrees.
- An agent on a computer, such as Claude Code, can read the day and log meals and sets through Workfreak MCP. The server passes on an encrypted copy that it cannot read. Pairing needs an invite code.

## Pages

- [Home](${siteUrl}/en): what the app does, with examples
- [Move an API key to the phone](${siteUrl}/en/key): turns a key into a QR code in the browser, without sending it anywhere
- [Privacy policy](${siteUrl}/en/privacy): what data is used, who receives it and how to delete it
- [Terms of use](${siteUrl}/en/terms)
- Home page in other languages: ${langs
  .filter((l) => l !== "en")
  .map((l) => `[${langInfo[l].name}](${siteUrl}${langPath(l)})`)
  .join(", ")}

## Source code

- [Repository](${sourceUrl})
- [Workfreak MCP](${sourceUrl}/tree/main/mcp): setup for agents, with a demo that needs no phone
- [How to contribute](${sourceUrl}/blob/main/CONTRIBUTING.md)

Contact: ${supportEmail}
`;

export function GET() {
  return new Response(text, {
    headers: { "content-type": "text/plain; charset=utf-8" },
  });
}
