import type { Metadata } from "next";

import { LegalPage } from "../../components/LegalPage";
import type { Lang } from "../../i18n/langs";
import { terms } from "../../i18n/terms";
import { pageMeta } from "../../meta";

type Props = { params: Promise<{ lang: string }> };

const sections = [
  "who",
  "service",
  "health",
  "rules",
  "code",
  "liability",
  "law",
] as const;

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const lang = (await params).lang as Lang;
  const { title, description } = terms[lang];
  return pageMeta(lang, "terms", {
    title: `${title} · Workfreak`,
    description,
  });
}

export default async function TermsOfUse({ params }: Props) {
  const lang = (await params).lang as Lang;
  const text = terms[lang];
  return (
    <LegalPage
      lang={lang}
      page="terms"
      title={text.title}
      lead={text.lead}
      sections={sections.map((key) => text[key])}
    />
  );
}
