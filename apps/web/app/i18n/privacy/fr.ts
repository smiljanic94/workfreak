import type { Policy } from "./sr";

export const fr: Policy = {
  title: "Politique de confidentialité",
  description:
    "Quelles données Workfreak utilise, qui les reçoit, combien de temps nous les gardons et comment les effacer.",
  updated: "Dernière modification : {1}.",
  lead: "Ce texte concerne l'app Workfreak et le site workfreak.me. Il dit quelles données nous utilisons, qui les reçoit et comment tu les effaces.",
  missing: "[nom ou société à indiquer ici]",
  who: {
    title: "Qui est responsable",
    text: [
      "Responsable de tes données : {1}. Pour toute question ou demande, écris à support@workfreak.me.",
    ],
  },
  site: {
    title: "Quand tu utilises le site",
    text: [
      "Quand tu t'inscris à l'accès anticipé, nous gardons ton e-mail et la date, avec ton consentement. Ils servent uniquement à l'invitation.",
      "Quand tu choisis une langue, le cookie « lang » la retient pendant un an. Le site n'a ni publicité ni suivi des visites.",
      "La page workfreak.me/key transforme ta clé API en QR code dans ton navigateur. Elle n'envoie la clé ni à nous ni à d'autres et ne l'enregistre pas.",
      "Les sociétés qui hébergent le site et notre serveur traitent ton adresse IP pour pouvoir te répondre. Notre serveur la garde en mémoire 24 heures au plus pour limiter les essais répétés et ne l'écrit pas dans la base de données.",
    ],
  },
  phone: {
    title: "Ce qui est gardé sur ton iPhone",
    text: [
      "Les repas, les séances, les habitudes, les notes, les conversations, la taille, le sexe, l'année de naissance et les objectifs sont gardés sur ton iPhone. Ils peuvent aussi se trouver dans sa sauvegarde, si tu en fais une.",
      "Si tu l'autorises, l'app lit dans Apple Health les pas, la dépense, le poids, le sommeil, le pouls, la variabilité de la fréquence cardiaque, la forme physique et les séances. L'app de la montre y écrit ta séance. Nous ne vendons pas ces données et ne les utilisons pas pour la publicité.",
      "Nous lisons ton calendrier seulement avec ta permission, pour trouver des moments libres. Apple transforme la voix en texte, donc l'enregistrement peut passer par ses serveurs.",
    ],
  },
  assistant: {
    title: "Ce qui va à l'assistant",
    text: [
      "L'assistant est facultatif. Une fois connecté, il envoie des données à la société dont le modèle répond. Avec un code d'invitation, c'est Anthropic, qui crée Claude. Avec ta propre clé, c'est la société que tu choisis : Anthropic ou OpenAI. Cela arrive quand tu lui écris et quand l'app demande elle-même une suggestion pour toi.",
      "Il s'agit de tes messages et photos de repas, des repas et séances saisis, des habitudes, des notes, des objectifs, des heures de lever et de séance que tu indiques, du poids, du sommeil, des pas, de la dépense, du pouls au repos, de la variabilité du pouls et des heures où tu es pris. Avec les chiffres du jour partent aussi le bilan d'une semaine avec comparaison, le changement que tu as accepté pour la suivante et un résumé des quatre dernières semaines : moyennes par semaine, apport moyen par jour de la semaine et exercices qui stagnent.",
      "L'app n'envoie pas ton nom, ton e-mail, ta date de naissance, ta taille, ton sexe, ta position ni les noms des réunions. Si tu les écris dans un message, ils partent avec lui.",
      "Certaines de ces données concernent ta santé, nous les envoyons donc seulement avec ton consentement, donné pour chaque société séparément. Tu le retires en déconnectant l'assistant dans Compte.",
      "Selon ses conditions, Anthropic n'entraîne pas de modèles avec ces données et les efface en général sous 30 jours. Elle les garde plus longtemps quand la loi ou la protection contre les abus l'exige.",
      "À chaque demande envoyée à OpenAI, l'app demande de ne pas enregistrer la réponse. Les conditions de ton compte chez OpenAI disent ce qu'elle fait d'autre avec les données.",
    ],
  },
  ways: {
    title: "Ta propre clé ou notre serveur",
    text: [
      "Avec ta propre clé, les données vont directement de l'iPhone à Anthropic ou à OpenAI, selon la société de la clé, et selon les conditions de ton compte chez eux. Notre serveur n'intervient pas et la clé reste sur l'iPhone.",
      "Avec un code d'invitation, les messages passent par notre serveur, qui les transmet et ne les garde pas. La base de données contient le nom de l'invitation, le nombre de messages et de tokens par jour, et des empreintes du code et du token à la place des originaux. L'empreinte du token ne permet pas de lire le token, et un code ne sert qu'une fois. Nous en avons besoin pour faire fonctionner l'assistant et limiter l'usage.",
    ],
  },
  agents: {
    title: "Agents sur ton ordinateur",
    text: [
      "C'est désactivé tant que tu ne connectes pas toi-même un ordinateur. L'iPhone envoie alors une copie de tes repas, séances, objectifs et notes des 90 derniers jours, et son fuseau horaire. Les pas, le sommeil et le poids d'Apple Health n'y sont que si tu les actives à part.",
      "L'iPhone chiffre la copie, et seuls l'iPhone et ton ordinateur ont la clé. La copie et ce qu'un agent note passent par notre serveur, qui ne peut pas les lire. Il voit l'adresse IP, l'heure et la taille des données. La base de données n'indique pas à qui est la copie.",
      "Un agent sur ton ordinateur, comme Claude Code, envoie ce qu'il lit à l'entreprise dont il utilise le modèle, selon les conditions de ton compte chez elle.",
      "Quand tu déconnectes dans Compte, nous effaçons la copie de notre serveur. Nous l'effaçons aussi si l'iPhone ne donne pas signe pendant 14 jours.",
    ],
  },
  keep: {
    title: "Combien de temps nous gardons les données",
    text: [
      "Nous effaçons les e-mails du site après 12 mois, l'usage quotidien après 90 jours et les invitations inutilisées après 30 jours.",
      "Nous gardons ton nom et ton compte sur notre serveur jusqu'à ce que tu déconnectes l'assistant dans Compte ou que tu demandes leur suppression.",
    ],
  },
  partners: {
    title: "Qui traite des données pour nous",
    text: [
      "Vercel héberge le site, Railway héberge le serveur et la base de données, et Anthropic fournit les réponses de l'assistant, ou OpenAI si tu ajoutes une clé de chez eux. Les données peuvent donc être traitées aux États-Unis et dans d'autres pays hors de Serbie et de l'UE.",
    ],
  },
  rights: {
    title: "Tes droits et la suppression",
    text: [
      "Tu peux demander à voir, corriger, copier ou effacer tes données, limiter leur utilisation, t'y opposer et retirer ton consentement. Écris à support@workfreak.me, nous répondons sous 30 jours.",
      "Ton compte sur notre serveur est effacé dès que tu déconnectes l'assistant dans Compte, et tu peux aussi nous écrire. Nous effaçons ton e-mail du site à ta demande. Tu effaces les repas, séances, habitudes, conversations et notes dans Compte. Avant de supprimer l'app, déconnecte aussi l'assistant à cet endroit.",
      "Tu peux aussi déposer une plainte auprès de l'autorité serbe de protection des données ou de celle de ton pays.",
    ],
  },
  age: {
    title: "Âge et santé",
    text: [
      "Workfreak s'adresse aux personnes de 18 ans et plus. Les suggestions de l'assistant sont des estimations et ne remplacent pas l'avis d'un médecin ou d'un diététicien.",
    ],
  },
};
