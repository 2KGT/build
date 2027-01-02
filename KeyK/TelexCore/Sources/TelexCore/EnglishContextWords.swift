enum EnglishContextWords {
    static let words: Set<String> = parse(wordList)

    static let restoreOnly: Set<String> = parse(restoreOnlyList)

    static let neutralLoanwords: Set<String> = parse("""
        app apps email mail wifi web blog file files link links game games chat
        team teams fan fans form font menu tab tabs click share live stream
        video videos photo photos camera laptop phone sim online offline admin
        mod spam virus download upload update comment comments post posts story
        feed group groups page pages shop sale size order ship voucher deal
        combo view views like likes sub vlog idol hot top vip pro logo banner
        code demo test server client account profile password login logout
        macos ios windows android linux mac macbook imac iphone ipad ipod
        airpods apple gmail youtube facebook messenger instagram
        tiktok telegram whatsapp viber zalo discord slack zoom chrome
        safari firefox edge excel powerpoint outlook onedrive dropbox
        notion figma canva netflix spotify shopee lazada tiki grab momo
        vnpay viettel vinaphone mobifone samsung xiaomi oppo huawei
        """)

    static let maxLength = 12

    static let functionWords: Set<String> = parse("""
        i you he she it we they me him her us them
        my your his its our their mine yours hers ours theirs
        this that these those who whom whose which what
        myself yourself himself herself itself ourselves themselves
        is am are was were be been being
        do does did have has had having
        will would shall should can could may might must
        an the some any every each all both few many much
        several such other another
        of to in on at by for with from into onto over under about
        after before between through during without within
        along across behind beyond upon
        and or but nor so yet if then than because while when where
        why how though although unless until whether since as
        not there
        """)

    static let predecessorGates: [(word: String, predecessors: Set<String>)] = parseGates("""
        been: have has had having ve
        """)

    static let contractionTails: Set<String> = parse("""
        ve re ll
        """)

    static let runKeepers: Set<String> = parse("""
        arms arts axis bar bars bee beef bees boom bow box burns burst bus car cars
        char charts chef cheers corps cow cows dawn gas keen lawn lee max mix moon
        nor own par parts per queen rams rats reef refer refers reset rest roof room
        roots row rows rust sets sex sir six sofa sorts suns surf tar tax tee teen
        terms texts town tree trust var verse virus war wars
        """)

    static let codeAcronyms: Set<String> = parse("""
        id ids url uri api ui ux ok ip io os fk sql json xml html css js pdf csv
        uuid guid dto dao gb en vi us uk ai qr nft faq
        """)

    static let contractionStems: Set<String> = parse("""
        do does did is are was were has have had wo ca could should would might must
        need dare sha ai may there here where what who how why when that this it let
        i you we they he she
        """)

    static let capsAcronyms: Set<String> = parse("""
        asap isp ussr wwdc wwf aapl eeg eek ootd awe
        """)

    private static func parseGates(_ list: String) -> [(word: String, predecessors: Set<String>)] {
        var rules: [(word: String, predecessors: Set<String>)] = []
        for line in list.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let word = parts[0].split(separator: " ").first else { continue }
            let preds = Set(parts[1].split(separator: " ").map(String.init))
            guard !preds.isEmpty else { continue }
            rules.append((String(word), preds))
        }
        precondition(rules.count <= 8, "predecessorGates: at most 8 rules (UInt8 mask)")
        return rules
    }

    static let retroClassList = """
        P: i you he she it we they there who this that these those
        O: me him her us them it you
        D: the a an my your his her its our their this that these those some any every each no all both
        B: is am are was were be been being has have had do does did will would shall should can could may might must not
        R: of in on at to for with from by about into onto over under after before between through during without within along across behind beyond upon as like
        C: and or but nor so yet if then than because while when where why how though although unless until whether since as what which who whom whose that
        X: did
        """

    static let retroClasses: [String: UInt8] = {
        var map: [String: UInt8] = [:]
        for line in retroClassList.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let letter = parts[0].first(where: { $0 != " " }),
                  let bit = RetroEnglish.classLetters.firstIndex(of: letter) else { continue }
            for w in parts[1].split(separator: " ") {
                map[String(w), default: 0] |= UInt8(1) << UInt8(bit)
            }
        }
        return map
    }()

    static func gateIndex(of w: String) -> Int? {
        for (i, r) in predecessorGates.enumerated() where r.word == w { return i }
        return nil
    }

    static func predecessorBits(of w: String) -> UInt8 {
        var bits: UInt8 = 0
        for (i, r) in predecessorGates.enumerated() where r.predecessors.contains(w) {
            bits |= UInt8(1) << UInt8(i)
        }
        return bits
    }

    private static func parse(_ list: String) -> Set<String> {
        var set = Set<String>(minimumCapacity: 512)
        for token in list.split(whereSeparator: { $0 == " " || $0 == "\n" }) {
            set.insert(String(token))
        }
        return set
    }

    private static let wordList = [
        """
        i you he she it we they
        me him her us them
        my your his its our their
        mine yours hers ours theirs
        this that these those
        who whom whose which what
        myself yourself himself herself itself ourselves themselves
        """,
        """
        is am are was were be been being
        do does did done doing
        have has had having
        will would shall should
        can could may might must
        get gets got go goes going
        make makes made take takes took
        see saw seen know knew want wants
        need needs like likes use uses used
        say says said come comes came
        think thinks look looks find found
        give gives tell work works call calls
        """,
        """
        an the some any every each
        all both half few many much more most
        several enough such other another same
        """,
        """
        of to in on at by for with from
        into onto up out off over under about
        after before between through during without
        within along across behind beyond upon
        """,
        """
        and or but nor so yet if then than
        because while when where why how though
        although unless until whether since as
        """,
        """
        not here there now just only also too very
        default
        back down new old good great big
        small little long high low right left
        next last first one two three
        again always never often still even much
        day time way man men people thing things
        """,
        """
        runs loans songs sons moms cams lens rays vans
        bans tins tans dams hams thus
        """,
        """
        air ais ams ans arm asn asp bangs barn
        beer beest bens best bins bits bons boost boots born
        burn cans caps cast cats chair chans chaos charm
        chens chest chips choes choir chose cons corn cost
        cums cups cuts dans days deer deest dims dist
        docs doms dons dust ems ens eos est gaps gary
        gays hair hangs hans harm hats hays heer heest
        here hero hist hits hoest hongs horn host hungs inf
        ins ira ist its keeps kens kits langs lans laos
        last lats lays leer leest leos lets lips lisa
        list loes loest longs loops lose lost lots luis
        mais mans mary mats mays meest meets mens mere mias
        most must nams neer neest neos nest nons norm
        nuts oer oes oops owns past pest pets pics queens
        queest quest taxi teest term test thais thats theer
        theest there these tims tips tits toer toes toest
        toms tops towns turn ums ups uri urw usa usc
        vary vast vees veest vias visa vons was
        """,
    ].joined(separator: "\n")

    private static let restoreOnlyList = """
        a
        wow ok okay oh ah aha hey hi hello yay yeah
        yep nope oops ouch hmm huh haha hehe lol omg
        wtf bye sorry thanks thank please welcome congrats
        cool wonderful awesome amazing
        """
}

public enum EnglishContextLookup {
    public static func opensEnglishRun(_ w: String) -> Bool { EnglishContextWords.words.contains(w) }
    public static func isFunctionWord(_ w: String) -> Bool {
        EnglishContextWords.functionWords.contains(w)
    }
    public static func isNeutralLoanword(_ w: String) -> Bool {
        EnglishContextWords.neutralLoanwords.contains(w)
    }
}
