import type { Policy } from "./sr";

export const es: Policy = {
  title: "Política de privacidad",
  description:
    "Qué datos usa Workfreak, quién los recibe, cuánto tiempo los guardamos y cómo borrarlos.",
  updated: "Último cambio: {1}.",
  lead: "Esto se aplica a la app Workfreak y al sitio workfreak.me. Aquí dice qué datos usamos, quién los recibe y cómo los borras.",
  missing: "[aquí va el nombre o la empresa]",
  who: {
    title: "Quién es responsable",
    text: [
      "Responsable de tus datos: {1}. Para preguntas y solicitudes, escribe a support@workfreak.me.",
    ],
  },
  site: {
    title: "Cuando usas el sitio",
    text: [
      "Cuando te apuntas al acceso anticipado, guardamos tu correo y la fecha con tu consentimiento. Solo los usamos para la invitación.",
      "Cuando eliges un idioma, la cookie «lang» lo recuerda durante un año. El sitio no tiene anuncios ni seguimiento de visitas.",
      "La página workfreak.me/key convierte tu clave API en un código QR en tu navegador. No envía la clave ni a nosotros ni a nadie más, y no la guarda.",
      "Las empresas que alojan el sitio y nuestro servidor procesan tu dirección IP para poder responderte. Nuestro servidor la mantiene en memoria como máximo 24 horas para limitar los intentos repetidos y no la escribe en la base de datos.",
    ],
  },
  phone: {
    title: "Qué se guarda en tu iPhone",
    text: [
      "Las comidas, los entrenos, los hábitos, las notas, las conversaciones, la altura, el sexo, el año de nacimiento y los objetivos se guardan en tu iPhone. También pueden estar en su copia de seguridad, si la haces.",
      "Si lo permites, la app lee de Apple Health los pasos, el gasto, el peso, el sueño, el pulso, la variabilidad de la frecuencia cardíaca, la forma física y los entrenos. La app del reloj escribe allí tu entreno. No vendemos estos datos ni los usamos para anuncios.",
      "Leemos tu calendario solo con permiso, para encontrar huecos libres. Apple convierte la voz en texto, así que la grabación puede llegar a sus servidores.",
    ],
  },
  assistant: {
    title: "Qué va al asistente",
    text: [
      "El asistente es opcional. Cuando lo conectas, los datos van a la empresa cuyo modelo responde. Con un código de invitación es Anthropic, que hace Claude. Con tu propia clave es la empresa que elijas: Anthropic u OpenAI. Van cuando le escribes y cuando la app pide por su cuenta una sugerencia para ti.",
      "Van tus mensajes y fotos de comidas, las comidas y los entrenos registrados, los hábitos, las notas, los objetivos, la hora de levantarte y de entrenar que indiques, el peso, el sueño, los pasos, el gasto, el pulso en reposo, la variabilidad del pulso y las horas en que tienes compromisos. Junto a los números de hoy van también el resumen de una semana con comparación, el cambio que aceptaste para la siguiente y un resumen de las últimas cuatro semanas: medias semanales, consumo medio por día de la semana y ejercicios estancados.",
      "La app no envía tu nombre, correo, fecha de nacimiento, altura, sexo, ubicación ni los nombres de las reuniones. Si los escribes en un mensaje, van con él.",
      "Algunos de estos datos son sobre tu salud, así que solo los enviamos con tu consentimiento, que das para cada empresa por separado. Lo retiras al desconectar el asistente en Cuenta.",
      "Según sus condiciones, Anthropic no entrena modelos con estos datos y normalmente los borra en un plazo de 30 días. Los guarda más tiempo cuando lo exige la ley o la protección contra abusos.",
      "En cada petición a OpenAI, la app pide que no se guarde la respuesta. Las condiciones de tu cuenta con OpenAI dicen qué más hace con los datos.",
    ],
  },
  ways: {
    title: "Tu propia clave o nuestro servidor",
    text: [
      "Con tu propia clave, los datos van directamente del iPhone a Anthropic u OpenAI, según de quién sea la clave, y según las condiciones de tu cuenta con ellos. Nuestro servidor no interviene y la clave se queda en el iPhone.",
      "Con un código de invitación, los mensajes pasan por nuestro servidor, que los reenvía y no los guarda. La base de datos contiene el nombre de la invitación, el número de mensajes y tokens por día, y huellas del código y del token en lugar de los originales. La huella del token no permite leer el token, y un código solo sirve una vez. Lo necesitamos para que funcione el asistente y para limitar el uso.",
    ],
  },
  agents: {
    title: "Agentes en tu ordenador",
    text: [
      "Está desactivado hasta que tú conectes un ordenador. Entonces el iPhone envía una copia de tus comidas, entrenos, objetivos y notas de los últimos 90 días, y su zona horaria. Los pasos, el sueño y el peso de Apple Health solo se incluyen si los activas aparte.",
      "El iPhone cifra la copia, y solo el iPhone y tu ordenador tienen la clave. La copia y lo que registra un agente pasan por nuestro servidor, que no puede leerlos. Ve la dirección IP, la hora y el tamaño de los datos. En la base de datos no consta de quién es la copia.",
      "Un agente en tu ordenador, como Claude Code, envía lo que lee a la empresa cuyo modelo usa, según las condiciones de tu cuenta con ella.",
      "Cuando desconectas en Cuenta, borramos la copia de nuestro servidor. También la borramos si el iPhone no se comunica durante 14 días.",
    ],
  },
  keep: {
    title: "Cuánto tiempo guardamos los datos",
    text: [
      "Borramos los correos del sitio a los 12 meses, el uso diario a los 90 días y las invitaciones sin usar a los 30 días.",
      "Guardamos tu nombre y tu cuenta en nuestro servidor hasta que desconectes el asistente en Cuenta o pidas borrarlos.",
    ],
  },
  partners: {
    title: "Quién procesa datos por nosotros",
    text: [
      "Vercel aloja el sitio, Railway aloja el servidor y la base de datos, y Anthropic da las respuestas del asistente, u OpenAI si añades una clave suya. Por eso los datos pueden procesarse en EE. UU. y en otros países fuera de Serbia y de la UE.",
    ],
  },
  rights: {
    title: "Tus derechos y el borrado",
    text: [
      "Puedes pedir ver, corregir, copiar o borrar tus datos, limitar su uso, oponerte a él y retirar tu consentimiento. Escribe a support@workfreak.me y respondemos en un plazo de 30 días.",
      "Tu cuenta en nuestro servidor se borra en cuanto desconectas el asistente en Cuenta, y también puedes escribirnos. Borramos tu correo del sitio cuando lo pides. Las comidas, los entrenos, los hábitos, las conversaciones y las notas los borras en Cuenta. Antes de borrar la app, desconecta allí también el asistente.",
      "También puedes reclamar ante la autoridad serbia de protección de datos o ante la de tu país.",
    ],
  },
  age: {
    title: "Edad y salud",
    text: [
      "Workfreak es para personas de 18 años o más. Las sugerencias del asistente son estimaciones y no sustituyen el consejo de un médico o nutricionista.",
    ],
  },
};
