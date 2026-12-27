import type { Metadata } from "next";

import { LegalPage } from "../../components/LegalPage";
import type { Lang } from "../../i18n/langs";
import { policies } from "../../i18n/privacy";
import { pageMeta } from "../../meta";

type Props = { params: Promise<{ lang: string }> };

const sections = [
  "who",
  "site",
  "phone",
  "assistant",
  "ways",
  "agents",
  "keep",
  "partners",
  "rights",
  "age",
] as const;

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const lang = (await params).lang as Lang;
  const { title, description } = policies[lang];
  return pageMeta(lang, "privacy", {
    title: `${title} · Workfreak`,
    description,
  });
}

export default async function Privacy({ params }: Props) {
  const lang = (await params).lang as Lang;
  const policy = policies[lang];
  return (
    <LegalPage
      lang={lang}
      page="privacy"
      title={policy.title}
      lead={policy.lead}
      sections={sections.map((key) => policy[key])}
    />
  );
}
