import type { Policy } from "./sr";

export const en: Policy = {
  title: "Privacy policy",
  description:
    "What data Workfreak uses, who receives it, how long we keep it and how to delete it.",
  updated: "Last changed: {1}.",
  lead: "This covers the Workfreak app and the website workfreak.me. It says what data we use, who receives it and how you delete it.",
  missing: "[name or company goes here]",
  who: {
    title: "Who is responsible",
    text: [
      "{1} is responsible for your data. For questions and requests, write to support@workfreak.me.",
    ],
  },
  site: {
    title: "When you use the website",
    text: [
      "When you sign up for early access, we store your email and the date, with your consent. We use them only for the invite.",
      "When you pick a language, a cookie named “lang” remembers it for a year. The website has no ads and no visitor tracking.",
      "The page workfreak.me/key turns your API key into a QR code in your browser. It does not send the key to us or anyone else and does not store it.",
      "The companies that host the website and our server process your IP address so they can reply to you. Our server holds it in memory for up to 24 hours to limit repeated attempts and does not write it to the database.",
    ],
  },
  phone: {
    title: "What is stored on your phone",
    text: [
      "Meals, workouts, habits, notes, conversations, height, sex, year of birth and goals are stored on your phone. They can also be in your phone's backup, if you make one.",
      "If you allow it, the app reads steps, energy burned, weight, sleep, heart rate, heart rate variability, fitness level and workouts from Apple Health. The watch app writes your workout there. We do not sell this data or use it for ads.",
      "We read your calendar only with permission, to find free time. Apple turns speech into text, so the recording may go to its servers.",
    ],
  },
  assistant: {
    title: "What goes to the assistant",
    text: [
      "The assistant is optional. Once you connect it, data goes to the company whose model answers. With an invite code, that is Anthropic, which makes Claude. With your own key, it is the company you choose, Anthropic or OpenAI. It goes when you write to the assistant and when the app itself asks for a suggestion for you.",
      "This includes your messages and meal photos, logged meals and workouts, habits, notes, goals, the wake-up and workout times you enter, weight, sleep, steps, energy burned, resting heart rate, heart rate variability and the hours when you are busy. Along with today's numbers go a one-week review with a comparison, the change you accepted for the next week, and a summary of the last four weeks: weekly averages, average intake by day of the week and lifts that stopped improving.",
      "The app does not send your name, email, date of birth, height, sex, location or meeting names. If you write them in a message, they go with it.",
      "Some of this data is about your health, so we send it only with your consent, given for each company separately. You withdraw it by disconnecting the assistant in Account.",
      "Under Anthropic's terms, it does not train models on this data and usually deletes it within 30 days. It keeps data longer when the law or protection against misuse requires it.",
      "With every request to OpenAI, the app asks it not to store the reply. The terms of your account with OpenAI say what else it does with the data.",
    ],
  },
  ways: {
    title: "Your own key or our server",
    text: [
      "With your own key, data goes straight from your phone to Anthropic or OpenAI, depending on whose key it is, under the terms of your account with them. Our server is not involved, and the key stays on your phone.",
      "With an invite code, messages pass through our server, which forwards them and does not store them. The database holds the name on the invite, the number of messages and tokens per day, and fingerprints of the code and token instead of the originals. The token's fingerprint cannot be turned back into the token, and a code works only once. We need this to run the assistant and limit usage.",
    ],
  },
  agents: {
    title: "Agents on your computer",
    text: [
      "This is off until you connect a computer yourself. Your phone then sends a copy of your meals, workouts, goals and notes from the last 90 days, and its time zone. Steps, sleep and weight from Apple Health are included only if you turn them on separately.",
      "Your phone encrypts the copy, and only your phone and your computer have the key. The copy and anything an agent logs pass through our server, which cannot read them. It sees the IP address, the time and the size of the data. The database does not say whose copy it is.",
      "An agent on your computer, such as Claude Code, sends what it reads to the company whose model it uses, under the terms of your account with them.",
      "When you disconnect in Account, we delete the copy from our server. We also delete it if your phone has not been in touch for 14 days.",
    ],
  },
  keep: {
    title: "How long we keep data",
    text: [
      "We delete emails from the website after 12 months, daily usage after 90 days and unused invites after 30 days.",
      "We keep your name and account on our server until you disconnect the assistant in Account or ask us to delete them.",
    ],
  },
  partners: {
    title: "Who processes data for us",
    text: [
      "Vercel hosts the website, Railway hosts the server and database, and Anthropic provides the assistant's answers, or OpenAI if you add an OpenAI key. Data may therefore be processed in the US and other countries outside Serbia and the EU.",
    ],
  },
  rights: {
    title: "Your rights and deletion",
    text: [
      "You can ask to see, correct, copy or delete your data, restrict or object to its use, and withdraw consent. Write to support@workfreak.me and we will reply within 30 days.",
      "Your account on our server is deleted as soon as you disconnect the assistant in Account, or you can write to us. We delete your email from the website when you ask. You delete meals, workouts, habits, conversations and notes in Account. Before you delete the app, disconnect the assistant there too.",
      "You can also complain to the Serbian Commissioner for Information of Public Importance and Personal Data Protection, or to the authority in your country.",
    ],
  },
  age: {
    title: "Age and health",
    text: [
      "Workfreak is for people aged 18 and over. The assistant's suggestions are estimates and do not replace advice from a doctor or dietitian.",
    ],
  },
};
