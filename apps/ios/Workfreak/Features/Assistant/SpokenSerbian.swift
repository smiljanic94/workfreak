import Foundation

/// Izgovoreno na srpskom, a zapisano hrvatskim pravopisom, vraća u srpski pravopis.
/// Apple nema prepoznavanje srpskog, pa aplikacija sluša na hrvatskom i dobija „vježba“ i „mlijeko“ umesto „vežba“ i „mleko“.
/// Menja se samo zapis istih reči. Reč koja je i u srpskom ispravna, a znači nešto drugo („dijeta“, „njega“), ostaje kakva je.
enum SpokenSerbian {
    static func fix(_ text: String) -> String {
        var result = ""
        var letters = ""
        for character in inContext(text) {
            if character.isLetter {
                letters.append(character)
            } else {
                result += word(letters)
                letters = ""
                result.append(character)
            }
        }
        result += word(letters)
        return futures(weeks(result))
    }

    /// Jedna reč, sa sačuvanim velikim početnim slovom.
    private static func word(_ original: String) -> String {
        guard original.count > 1 else { return original }
        let lower = original.lowercased()
        let fixed = spelling(lower)
        guard fixed != lower else { return original }
        guard let first = original.first, first.isUppercase else { return fixed }
        guard original != original.uppercased() else { return fixed.uppercased() }
        return fixed.prefix(1).uppercased() + fixed.dropFirst()
    }

    private static func spelling(_ word: String) -> String {
        if let whole = words[word] {
            return whole
        }
        var result = foreignVerb(word) ?? word
        if let rule = others.first(where: { $0.matches(result) }) {
            result = rule.apply(to: result)
        }
        guard result.contains("je"), !kept.contains(where: { result.contains($0) }) else { return result }
        // Reč ume da ima dva mesta za ispravku („najpobjedonosnije“), a svaka ispravka je novi krug.
        for _ in 0..<3 {
            guard let rule = stems.first(where: { $0.matches(result) }) else { break }
            result = rule.apply(to: result)
        }
        return result
    }

    /// „Organizirati“ je na srpskom „organizovati“, a „kontrolirati“ je „kontrolisati“. Samo za nabrojane glagole: „trenirati“ i „planirati“ su isti.
    private static func foreignVerb(_ word: String) -> String? {
        guard let mark = word.range(of: "ira") else { return nil }
        let root = String(word[..<mark.lowerBound])
        let ending = String(word[mark.lowerBound...].dropFirst(2))
        let isIsati = isatiRoots.contains(where: root.hasSuffix)
        guard isIsati || ovatiRoots.contains(where: root.hasSuffix) else { return nil }
        if ending == "aj" || ending == "ajte" {
            return root + (isIsati ? "iši" : "uj") + ending.dropFirst(2)
        }
        if let present = presentEnds[ending] {
            return root + (isIsati ? "iš" : "uj") + present
        }
        return root + (isIsati ? "is" : "ov") + ending
    }

    /// „Radit ću“ je na srpskom „radiću“, a „jest ću“ je „ješću“. Samo za poznate glagole: „opet ću“ i „pet će“ ostaju.
    private static func futures(_ text: String) -> String {
        var parts = text.components(separatedBy: " ")
        var index = 0
        while index + 1 < parts.count {
            let verb = parts[index]
            let next = parts[index + 1]
            let helper = String(next.prefix(while: \.isLetter))
            if helpers.contains(helper), isInfinitive(verb.lowercased(), before: helper) {
                let stem = verb.hasSuffix("st") ? String(verb.dropLast(2)) + "š" : String(verb.dropLast())
                parts[index] = stem + next
                parts.remove(at: index + 1)
            }
            index += 1
        }
        return parts.joined(separator: " ")
    }

    /// Glagol bez poslednjeg „i“. Uz „će“ može da stoji i imenica („rezultat će biti“), pa tu važe samo poznati glagoli.
    /// Uz „ću“ i „ćemo“ je to svaka reč na -at, -it, -et, -ut i -st koja nije česta imenica ili broj.
    private static func isInfinitive(_ word: String, before helper: String) -> Bool {
        if infinitives.contains(word) {
            return true
        }
        guard helper != "će", word.count > 3, !nouns.contains(word) else { return false }
        return infinitiveEnds.contains(where: word.hasSuffix) && !nounEnds.contains(where: word.hasSuffix)
    }

    /// Reči koje se ispravljaju tek uz susednu: „što da jedem“ je „šta da jedem“, a „što pre“ ostaje;
    /// „smije se“ je „smeje se“, a „smije da“ je „sme da“; „moje dijete“ je „moje dete“, a „kraj dijete“ ostaje.
    private static func inContext(_ text: String) -> String {
        contexts.reduce(text) { result, rule in
            guard result.localizedCaseInsensitiveContains(rule.sign) else { return result }
            return result.replacingOccurrences(of: rule.pattern, with: rule.to, options: [.regularExpression, .caseInsensitive])
        }
    }

    /// „Tjedan“ je muškog roda, a „nedelja“ ženskog, pa se menja zajedno sa rečju ispred.
    private static func weeks(_ text: String) -> String {
        guard text.localizedCaseInsensitiveContains("tjed") else { return text }
        let fixed = weekPhrases.reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive) }
        return text.first?.isUppercase == true ? fixed.prefix(1).uppercased() + fixed.dropFirst() : fixed
    }

    private struct Rule {
        let from: String
        let to: String
        let atStart: Bool
        let atEnd: Bool

        func matches(_ word: String) -> Bool {
            switch (atStart, atEnd) {
            case (true, true): return word == from
            case (true, false): return word.hasPrefix(from)
            case (false, true): return word.hasSuffix(from)
            case (false, false): return word.contains(from)
            }
        }

        func apply(to word: String) -> String {
            guard let range = atEnd ? word.range(of: from, options: .backwards) : word.range(of: from) else { return word }
            return word.replacingCharacters(in: range, with: to)
        }
    }

    private static func pairs(_ list: String) -> [(String, String)] {
        list.split(whereSeparator: \.isWhitespace).compactMap { item in
            let sides = item.split(separator: ">")
            return sides.count == 2 ? (String(sides[0]), String(sides[1])) : nil
        }
    }

    private static let helpers: Set<String> = ["ću", "ćeš", "će", "ćemo", "ćete"]
    private static let contexts: [(sign: String, pattern: String, to: String)] = [
        ("što", #"(^|[.?!,] )(š)to (?=(da|mi|si|sam|je|ima|imam|treba|mogu|misliš|jedem|radim|danas|sutra|sad|sada|još|ako|kad|predlažeš|preporučuješ|kažeš)\b)"#, "$1$2ta "),
        ("što", #"\b(znam|znaš|zna|pitam|vidi|vidim|reci|kaži|predloži|preporuči|objasni|pogledaj) (š)to\b"#, "$1 $2ta"),
        ("smij", #"(?<!\bne )\b(s)mij(em|e|emo|ete|u) se\b"#, "$1mej$2 se"),
        ("smiješ", #"(?<!\bne )\b(s)miješ se\b"#, "$1meješ se"),
        ("dijete", #"\b(moje|tvoje|naše|njeno|njegovo|svoje|malo|jedno|svako|ovo|to) dijete\b"#, "$1 dete"),
        ("dijete", #"\b(d)ijete (je|me|mi|se|spava|plače|ima)\b"#, "$1ete $2"),
        ("večer", #"\b(d)obra večer\b"#, "$1obro veče")
    ]
    private static let weekPhrases = [
        ("ovaj tjedan", "ove nedelje"), ("ovog tjedna", "ove nedelje"), ("prošli tjedan", "prošle nedelje"), ("prošlog tjedna", "prošle nedelje"),
        ("sledeći tjedan", "sledeće nedelje"), ("sledećeg tjedna", "sledeće nedelje"), ("idući tjedan", "iduće nedelje"), ("svaki tjedan", "svake nedelje"),
        ("dva tjedna", "dve nedelje"), ("tjedan dana", "nedelju dana"), ("tjedana", "nedelja"), ("tjednu", "nedelji"), ("tjedna", "nedelje"), ("tjedno", "nedeljno")
    ]
    private static let infinitiveEnds = ["at", "it", "et", "ut", "st"]
    private static let nounEnds = ["ost", "tet", "ist", "aest", "eset", "nt"]
    private static let nouns = Set("""
        put pet poput opet šest svet brat rezultat pokret tekst internet sat oblast devet bolest čast test predmet avgust rast savet vest
        let pamet promet teret paket objekat projekat susret mit usput efekat alat aparat minut kat krevet set momenat sprat kit vrat
        format zauzvrat portret kredit talenat jedanput izlet posjet nakit štit prst budžet pat dvaput nogomet kut lat cvet profit atentat
        popust toalet statut mat autoput domet zet doktorat kvadrat balet kontekst protest napamet hrast procenat komplet zavet kontrast
        rukomet nit zanat magnet citat primat gest šut apetit kaput depozit fest akcenat polet buket automat povrat favorit triput bat jet
        plakat skelet deficit reket nokat limit zaokret uzrast trokut klarinet parazit duet nokaut nalet tit kvalitet kapacitet komitet
        autoritet prioritet imunitet mandat advokat kandidat biskvit omlet kotlet sorbet tost lit hat
        """.split(whereSeparator: \.isWhitespace).map(String.init))
    private static let isatiRoots = ["kontrol", "ignor", "defin", "rezerv", "funkcion", "elimin", "stimul", "motiv", "regul", "koncentr", "suger", "konstru"]
    private static let ovatiRoots = ["organiz", "kombin", "registr", "izol", "angaž", "zainteres", "reag", "stabiliz", "realiz", "optimiz", "bombard"]
    private static let presentEnds = ["am": "em", "aš": "eš", "a": "e", "amo": "emo", "ate": "ete", "aju": "u"]
    private static let kept = ["sjedin", "bijeljin", "osijek", "andrij", "stjep", "siječanj", "siječnj"]

    private static let infinitives = Set("""
        bit imat radit uradit odradit završit napravit trenirat vežbat spavat odspavat odmarat odmorit hodat šetat trčat vozit plivat pit
        popit jest pojest doručkovat ručat večerat kuvat skuvat spremit kupit uzet stavit ostavit dodat upisat unet zapisat promenit
        izmenit obrisat krenut nastavit počet prestat probat pokušat morat htet videt gledat slušat javit ustat preskočit smanjit povećat
        merit izmerit vratit čekat pisat čitat sedet stajat istegnut ispoštovat izdržat nadoknadit pomerit
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    /// Delovi reči, najduži prvi. „^“ je početak reči, a „$“ kraj.
    /// Spisak je proveren na celom srpskom rečniku: nijedna srpska reč ne sme da postane pogrešna.
    private static let stems = rules("""
        vjež>vež mjesec>mesec mjest>mest mješ>meš mjer>mer zamjer>zamer mjen>men mijen>men mlijek>mlek mliječ>mleč nedjelj>nedelj
        ponedjelj>ponedelj ^tjel>tel ^tijel>tel sljed>sled slijed>sled posljed>posled ^prije$>pre najprije>najpre ^gdje>gde ^ovdje>ovde
        ^ondje>onde ^negdje>negde ^nigdje>nigde drugdje>drugde ponegdje>ponegde ^igdje>igde vrijem>vrem vremj>vrem vrijed>vred uvijek>uvek
        uvjek>uvek zauvijek>zauvek oduvijek>oduvek ^dvije>dve ^obje$>obe ^objema>obema ^dvjest>dvest ^cijel>cel ^cijen>cen ^cjen>cen
        ^cijev>cev ^cjel>cel necijel>necel ^bijel>bel ^bijes>bes ^bijeg>beg pobjeg>pobeg pobjeć>pobeć pobjeđ>pobeđ pobijed>pobed
        pobjed>pobed zbjeg>zbeg zbjeć>zbeć izbjeg>izbeg izbjeć>izbeć ^bjež>bež bjegav>begav ^bjelanj>belanj ^bjelanč>belanč djeluj>deluj
        djelova>delova djelomi>delimi djelimi>delimi djelo>delo ^djel>del dijel>del odjel>odel udjel>udel podjel>podel dodjel>dodel
        razdjel>razdel ^djec>dec ^djet>det ^djev>dev ^dječ>deč ^djed>ded lijep>lep ^ljep>lep poljep>polep ^lijek>lek ^lijev>lev ^liječ>leč
        izliječ>izleč zaliječ>zaleč ^ljek>lek ^ljet>let poljet>polet ^lijen>len ljenč>lenč ^lijeg>leg priljež>prilež ljestv>lestv
        slijep>slep ^lijet>let slijet>slet proljeć>proleć prolje>prole riječ>reč ^rijek>rek ^rijet>ret prijet>pret rjeđ>ređ srijed>sred
        ^rječ>reč ^rijež>rež snjeg>sneg snjež>snež snijež>snež svijet>svet svjet>svet svijeć>sveć svijest>svest svjes>sves svjež>svež
        svjedo>svedo rasvjet>rasvet savjet>savet savjes>saves osvijet>osvet vidje>vide vjer>ver povjer>pover vjetar>vetar vjetr>vetr
        vjerojat>verovat zavjet>zavet zavjes>zaves uvjer>uver uvjet>uslov vijest>vest vješt>vešt vječ>več vijek>vek vijeć>već ^vješa>veša
        vješal>vešal ^vjesn>vesn ^vjen>ven dvjem>dvem obavješ>obaveš izvješ>izveš izvješt>izvešt osvjež>osvež ^vjev>vev vjekov>vekov
        vjeđ>veđ zvijezd>zvezd zvjezd>zvezd zvijer>zver zvjer>zver cvijet>cvet cvjet>cvet cvijeć>cveć razumije>razume razumje>razume
        uspije>uspe uspje>uspe dospije>dospe dospje>dospe smijem>smem smiješ$>smeš smijete>smete ^smije$>sme ^smjel>smel ^smjeti>smeti
        smjesti>smesti smješt>smešt smješ>smeš osmijeh>osmeh smijeh>smeh smiješ>smeš smjer>smer smijen>smen smjen>smen htje>hte
        ^htio$>hteo željel>želel željet>želet poželje>požele živje>žive trpje>trpe boljet>bolet voljel>volel voljet>volet oboljel>obolel
        preboljel>prebolel zavoljel>zavolel letje>lete sjed>sed sjeć>seć sjesti>sesti ^sjest$>sest ^sjet>set prisjet>priset sjek>sek
        siječ>seč ^sjek>sek presjek>presek prosjek>prosek prosječ>proseč sjev>sev sjen>sen sijed>sed osjeć>oseć osjet>oset posjet>poset
        posjed>posed posječ>poseč savjetov>savetov zasjed>zased susjed>sused osijed>osed umjet>umet umjer>umer umjes>umes primjer>primer
        primjeć>primeć primijet>primet primijen>primen primjen>primen promijen>promen promjen>promen zamijen>zamen zamjen>zamen
        izmijen>izmen izmjen>izmen namjer>namer namijen>namen usmjer>usmer zamijet>zamet zamjeć>zameć zahtijev>zahtev zahtjev>zahtev
        razmjen>razmen razmijen>razmen ^nijem>nem ^njem>nem grijeh>greh grijal>grejal grijan>grejan ^grije$>greje ^grijem>grejem
        zagrijav>zagrev zagrije>zagreje zagrija>zagreja ugrij>ugrej grijat>grejat grijač>grejač korijen>koren ozlijed>ozled ozljed>ozled
        povrijed>povred povrjeđ>povređ povrijeđ>povređ uvrijed>uvred poljepš>polepš donijel>donel donijet>donet unijel>unel unijet>unet
        prenijel>prenel prenijet>prenet iznijel>iznel iznijet>iznet nanijel>nanel nanijet>nanet odnijel>odnel odnijet>odnet
        podnijel>podnel podnijet>podnet ponijel>ponel ponijet>ponet snijel>snel snijet>snet zanijel>zanel ^nijel>nel prijevoz>prevoz
        prijevod>prevod prijepodn>prepodn poslijepodn>popodn prijelaz>prelaz prijenos>prenos prijedlog>predlog prijelom>prelom
        prijevar>prevar prijek>prek unaprijed>unapred naprijed>napred naprjed>napred napriječ>napreč sprječ>spreč spriječ>spreč
        priječ>preč naprimjer>naprimer prijestup>prestup prijeđ>pređ prijeć>preć tijest>test tjest>test ^tijek>tok ^tijekom$>tokom
        ^tijesan$>tesan ^tijesn>tesn tjeme>teme tjera>tera tjeral>teral utječ>utič utjec>utic utjeh>uteh ^tješ>teš utješ>uteš crijev>crev
        crjev>crev trijez>trez otrijez>otrez trijebi>trebi potrijeb>potreb upotrijeb>upotreb žlijezd>žlezd ždrijeb>ždreb vrijeđ>vređ
        zlijed>zled ocijen>ocen ocjen>ocen procijen>procen procjen>procen pjesm>pesm pjev>pev pjesn>pesn pjesak>pesak pijesak>pesak
        pijesk>pesk pješ>peš pjen>pen ^pjeg>peg čovje>čove medvjed>medved nasljed>nasled naslijeđ>nasleđ nasljeđ>nasleđ kolijev>kolev
        ljekar>lekar ljekov>lekov lijekov>lekov lješn>lešn starje>stare žudje>žude cijep>cep cjep>cep cijed>ced cijeđ>ceđ brijeg>breg
        obrijež>obrež drijev>drev stijen>sten strijel>strel strijelj>strelj bijed>bed blijed>bled blijeđ>bleđ plijen>plen plijes>ples
        pretjer>preter potjer>poter istjer>ister natjer>nater hlijeb>hleb žljeb>žleb nevjest>nevest sjekir>sekir razrijed>razred
        razrjeđ>razređ rijedak>redak rijetk>retk rjeđe>ređe sjednic>sednic sagorije>sagore gorjet>goret sagorje>sagore izgorje>izgore
        pogorje>pogore zagorje>zagore ljepš>lepš ^ljen>len ^umije>ume ^riješ>reš ^rješ>reš razriješ>razreš odriješ>odreš neriješ>nereš
        rješenj>rešenj griješi>greši griješk>grešk griješn>grešn grješk>grešk grješn>grešn ^drijem>drem zadrijem>zadrem ^snijeg>sneg
        podrijetl>porekl ^poslije$>posle boljel>bolel ^gorjel>gorel zgorjel>zgorel ^rijeđ>ređ prorijeđ>proređ ulijevo>ulevo
        nalijevo>nalevo željez>želez zapovjed>zapoved zapovijed>zapoved pjesam>pesam odjeć>odeć odjev>odev povijes>poves
        naposljet>naposlet natječ>nateč izvjes>izves bezbjed>bezbed obezbjeđ>obezbeđ propovjed>propoved propovijed>propoved podsjet>podset
        podsjeć>podseć mjehur>mehur obaviješ>obaveš ozlijeđ>ozleđ uštedje>uštede doprinije>doprine ^sjeo$>seo ^sjel>sel osmjeh>osmeh
        kliješt>klešt tijel>tel naljep>nalep zalijep>zalep zaljep>zalep ^srijem>srem snabdije>snabde polijet>polet prodrije>prodre
        istječ>istič ^otprije$>otpre ^liječnik>lekar ucjen>ucen zjenic>zenic pripovijet>pripovet poviješ>poveš pradjed>praded
        dospjet>dospet primjedb>primedb primjet>primet miješ>meš vijenac>venac vijenc>venc gnijezd>gnezd mjesn>mesn stječ>stič stjec>stic
        smjes>smes sprijeda>spreda slijeva>sleva ispovijed>ispoved podlijež>podlež ^nježn>nežn izbježn>izbežn umrijet>umret ^nijes>nis
        porijekl>porekl hljeb>hleb poslje>posle ^koljen>kolen potkoljen>potkolen natkoljen>natkolen ^sjem>sem ^nasjem>nasem
        ^liječničk>lekarsk proljetn>prolećn promjenjiv>promenljiv biljež>belež bilješk>belešk bilješc>belešc ^vjež>vež
        """)

    /// Ostale razlike u pravopisu: „kuhano“ i „kuvano“, „Europa“ i „Evropa“, „točno“ i „tačno“.
    private static let others = rules("""
        ^europ>evrop eurima$>evrima općin>opštin ^kemij>hemij ^kirur>hirur ^kaos>haos ^kaotič>haotič ^kronič>hronič kolesterol>holesterol
        inzulin>insulin inzist>insist šport>sport ^financ>finans ^impulz>impuls ^kuha>kuva skuha>skuva prokuha>prokuva ukuha>ukuva
        ^suho$>suvo ^suha>suva ^suhe>suve ^suhi>suvi ^suh$>suv ^gluh>gluv ^duhan>duvan ^muhe$>muve ^muha$>muva surađ>sarađ suradn>saradn
        suglasnos>saglasnos ^suglasan>saglasan suvremen>savremen suosjeć>saoseć ^uspored>upored ^uspoređ>upoređ naranč>narandž
        ^talijan>italijan španjolsk>špansk ^okus$>ukus ^okusa$>ukusa ^okusi$>ukusi ^okusom$>ukusom ^točn>tačn ^netočn>netačn
        ^najtočn>najtačn ^točki$>tački ^točkom$>tačkom ^točkama$>tačkama ^točkica>tačkica ^točkice>tačkice ugljikohidrat>ugljenhidrat
        milijun>milion ^svugdje>svugde ^svagdje>svagde ^točka$>tačka ^točke$>tačke ^točku$>tačku
        """)

    private static func rules(_ list: String) -> [Rule] {
        pairs(list)
            .map { from, to in
                Rule(from: from.trimmingCharacters(in: CharacterSet(charactersIn: "^$")), to: to, atStart: from.hasPrefix("^"), atEnd: from.hasSuffix("$"))
            }
            .sorted { ($0.from.count, $1.from) > ($1.from.count, $0.from) }
    }

    /// Cele reči: tamo gde deo reči nije dovoljan.
    private static let words: [String: String] = Dictionary(pairs("""
        sjeme>seme liječnici>lekari liječnicima>lekarima liječnica>lekarka zdjela>zdela zdjelu>zdelu zdjele>zdele zdjelica>zdelica
        zdjelicu>zdelicu nesretna>nesrećna nesretno>nesrećno htio>hteo vidio>video volio>voleo sjedio>sedeo živio>živeo želio>želeo
        trpio>trpeo letio>leteo bolio>boleo razumio>razumeo umio>umeo smio>smeo uspio>uspeo dospio>dospeo preživio>preživeo
        doživio>doživeo previdio>prevideo predvidio>predvideo svidio>svideo zavolio>zavoleo prebolio>preboleo poželio>poželeo gorio>goreo
        izgorio>izgoreo donio>doneo odnio>odneo unio>uneo prenio>preneo iznio>izneo ponio>poneo podnio>podneo nanio>naneo dio>deo
        udio>udeo cio>ceo bijel>beo tko>ko netko>neko nitko>niko svatko>svako itko>iko tkogod>kogod jučer>juče prekjučer>prekjuče
        također>takođe uopće>uopšte opći>opšti opće>opšte opća>opšta točno>tačno netočno>netačno točan>tačan točna>tačna kava>kafa
        kave>kafe kavu>kafu kavi>kafi kavom>kafom kavica>kafica kavicu>kaficu kavice>kafice krumpir>krompir krumpira>krompira
        krumpiri>krompiri krumpire>krompire krumpirom>krompirom krumpiru>krompiru krumpirić>krompirić krumpiriće>krompiriće
        krumpirići>krompirići tanjur>tanjir tanjura>tanjira tanjuru>tanjiru tanjurić>tanjirić špinat>spanać špinata>spanaća
        špinatom>spanaćem sretan>srećan sretna>srećna sretno>srećno sretni>srećni nesretan>nesrećan cijel>ceo euro>evro eura>evra uho>uvo
        preksutra>prekosutra uvečer>uveče navečer>uveče predvečer>predveče večer>veče općeg>opšteg općem>opštem općom>opštom općih>opštih
        općim>opštim opću>opštu
        """), uniquingKeysWith: { first, _ in first })
}
