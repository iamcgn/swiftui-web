// The English schemes NLTagger answers without a trained model: each word's lexical class from
// word lists, endings and its neighbours; its lemma by English inflection (with the irregular
// verbs, nouns and comparisons); names by titles, common given names, places and company
// words; and a sentence's sentiment from a word list with negation and intensifiers, scaled to
// -1...1. Our own rules, written for this module; a guess where Apple's model would know better.

enum _EnglishTagging {
    struct Word {
        let text: String
        let lower: String
        let range: Range<String.Index>
        let sentenceStart: Bool
    }

    // MARK: Word lists

    static let determiners: Set<String> = [
        "the", "a", "an", "this", "that", "these", "those", "my", "your", "our", "their", "its", "some", "any", "no",
        "every", "each", "either", "neither", "all", "both", "another", "such", "what", "which", "whose", "much",
        "many", "few", "several", "whatever", "whichever", "enough", "less", "more", "most", "other",
    ]
    static let pronouns: Set<String> = [
        "i", "me", "you", "he", "him", "she", "it", "we", "us", "they", "them", "myself", "yourself", "himself",
        "herself", "itself", "ourselves", "yourselves", "themselves", "mine", "yours", "hers", "ours", "theirs",
        "who", "whom", "someone", "somebody", "something", "anyone", "anybody", "anything", "everyone",
        "everybody", "everything", "nothing", "nobody", "none", "whoever", "whomever", "one", "ones",
    ]
    static let subjects: Set<String> = ["i", "you", "he", "she", "it", "we", "they", "who"]
    static let prepositions: Set<String> = [
        "in", "on", "at", "by", "for", "with", "about", "against", "between", "into", "through", "during",
        "before", "after", "above", "below", "to", "from", "up", "down", "out", "off", "over", "under", "of",
        "near", "since", "until", "till", "upon", "within", "without", "among", "around", "across", "along",
        "behind", "beyond", "despite", "like", "toward", "towards", "per", "via", "onto", "inside", "outside",
        "beside", "besides", "beneath", "throughout", "unlike", "except", "amid", "versus", "past",
    ]
    static let conjunctions: Set<String> = [
        "and", "or", "but", "nor", "yet", "because", "although", "though", "while", "if", "unless", "whereas",
        "whether", "than", "once", "whenever", "wherever", "lest", "so",
    ]
    static let interjections: Set<String> = [
        "oh", "wow", "hey", "hello", "hi", "ok", "okay", "ouch", "oops", "alas", "hooray", "yay", "ah", "uh", "um",
        "hmm", "yes", "yeah", "nope", "yep", "bye", "goodbye", "thanks", "ugh", "whoa", "aha", "bravo",
    ]
    static let adverbs: Set<String> = [
        "very", "really", "quite", "too", "also", "just", "only", "even", "still", "already", "always", "never",
        "often", "sometimes", "usually", "seldom", "rarely", "here", "there", "now", "then", "today", "tonight",
        "tomorrow", "yesterday", "soon", "again", "almost", "well", "maybe", "perhaps", "however", "therefore",
        "rather", "ever", "instead", "away", "back", "forward", "ago", "together", "else", "anyway", "indeed",
        "somewhat", "nearly", "fast", "hard", "late", "early", "how", "when", "where", "why", "once", "twice",
        "please", "otherwise", "thus", "meanwhile", "later", "abroad", "downstairs", "upstairs", "everywhere",
        "somewhere", "anywhere", "nowhere", "yet", "sure", "pretty", "home",
    ]
    static let particles: Set<String> = ["not", "n't"]
    static let auxiliaries: Set<String> = [
        "be", "am", "is", "are", "was", "were", "been", "being", "have", "has", "had", "having", "do", "does",
        "did", "will", "would", "shall", "should", "can", "could", "may", "might", "must", "'m", "'re", "'s",
        "'ve", "'ll", "'d", "ought",
    ]
    static let modals: Set<String> = ["will", "would", "shall", "should", "can", "could", "may", "might", "must", "'ll", "'d", "do", "does", "did"]
    static let beForms: Set<String> = ["be", "am", "is", "are", "was", "were", "been", "being", "'m", "'re"]
    static let verbs: Set<String> = [
        "go", "get", "make", "know", "think", "take", "see", "come", "want", "look", "use", "find", "give", "tell",
        "work", "call", "try", "ask", "need", "feel", "become", "leave", "put", "mean", "keep", "let", "begin",
        "seem", "help", "talk", "turn", "start", "show", "hear", "play", "run", "move", "live", "believe", "hold",
        "bring", "happen", "write", "provide", "sit", "stand", "lose", "pay", "meet", "include", "continue", "set",
        "learn", "change", "lead", "understand", "watch", "follow", "stop", "create", "speak", "read", "allow",
        "add", "spend", "grow", "open", "walk", "win", "offer", "remember", "love", "consider", "appear", "buy",
        "wait", "serve", "die", "send", "expect", "build", "stay", "fall", "cut", "reach", "kill", "remain",
        "suggest", "raise", "pass", "sell", "require", "report", "decide", "pull", "eat", "drink", "sleep",
        "jump", "like", "hate", "say", "carry", "break", "drive", "fly", "swim", "sing", "dance", "cook",
        "close", "fix", "wash", "clean", "teach", "catch", "throw", "choose", "draw", "wear", "forget", "hope",
        "explain", "agree", "travel", "visit", "finish", "enjoy", "share", "save", "check", "join", "plan",
        "prefer", "arrive", "return", "answer", "listen", "laugh", "cry", "smile", "climb", "push", "fill",
        "hit", "hurt", "shut", "spread", "bite", "hide", "ride", "rise", "shake", "steal", "strike", "wake",
        "feed", "fight", "lend", "light", "seek", "shine", "shoot", "sink", "slide", "spin", "stick", "sting",
        "swing", "tear", "weep", "wind", "lie", "lay", "beat", "bind", "bleed", "blow", "breed", "dig", "freeze",
        "grind", "hang", "kneel", "lean", "leap", "mow", "prove", "sew", "shrink", "slay", "sow", "spit", "split",
        "stink", "stride", "string", "swear", "sweep", "swell", "tread", "weave", "wring", "order", "book",
        "text", "email", "love", "need", "deliver", "receive", "update", "download", "upload", "install", "type",
        "search", "post", "tap", "click", "scroll", "swipe", "rate", "review", "film", "record", "paint",
    ]
    static let adjectives: Set<String> = [
        "good", "new", "first", "last", "long", "great", "little", "own", "old", "right", "big", "high",
        "different", "small", "large", "next", "young", "important", "bad", "same", "able", "quick", "brown",
        "lazy", "happy", "sad", "red", "blue", "green", "yellow", "black", "white", "gray", "grey", "pink",
        "purple", "orange", "hot", "cold", "warm", "cool", "nice", "fine", "true", "false", "free", "full",
        "empty", "easy", "hard", "simple", "clear", "real", "sure", "whole", "best", "better", "worse", "worst",
        "strong", "weak", "early", "late", "short", "tall", "low", "deep", "wide", "narrow", "thin", "thick",
        "heavy", "light", "dark", "bright", "clean", "dirty", "dry", "wet", "rich", "poor", "cheap", "safe",
        "slow", "fast", "loud", "quiet", "soft", "sweet", "sour", "bitter", "fresh", "ready", "busy", "open",
        "close", "fair", "pretty", "ugly", "smart", "stupid", "kind", "mean", "angry", "calm", "brave", "proud",
        "glad", "sorry", "tired", "sick", "well", "ill", "alive", "dead", "main", "major", "minor", "public",
        "private", "local", "social", "political", "human", "national", "possible", "impossible", "likely",
        "certain", "recent", "special", "available", "popular", "beautiful", "wonderful", "terrible", "awful",
        "amazing", "excellent", "perfect", "lovely", "friendly", "lonely", "silly", "ugly", "holy", "daily",
        "weekly", "monthly", "yearly", "only", "elderly", "costly", "lively", "deadly", "favorite", "favourite",
        "huge", "tiny", "fun", "awesome", "fantastic", "horrible", "delicious", "boring", "interesting", "great",
    ]
    static let numbers: Set<String> = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
        "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty",
        "forty", "fifty", "sixty", "seventy", "eighty", "ninety", "hundred", "thousand", "million", "billion",
        "trillion", "dozen",
    ]

    /// Irregular forms and their lemmas: verbs, nouns and comparisons.
    static let irregular: [String: String] = {
        var table: [String: String] = [
            "am": "be", "is": "be", "are": "be", "was": "be", "were": "be", "been": "be", "being": "be",
            "'m": "be", "'re": "be", "has": "have", "had": "have", "having": "have", "'ve": "have", "does": "do",
            "did": "do", "done": "do", "doing": "do", "'ll": "will", "better": "good", "best": "good", "worse": "bad", "worst": "bad", "more": "much", "most": "much",
            "less": "little", "least": "little", "further": "far", "farther": "far", "furthest": "far",
            "farthest": "far",
        ]
        let verbs = [
            "arise arose arisen", "awake awoke awoken", "bear bore borne", "beat beat beaten", "become became become",
            "begin began begun", "bend bent bent", "bet bet bet", "bind bound bound", "bite bit bitten",
            "bleed bled bled", "blow blew blown", "break broke broken", "breed bred bred", "bring brought brought",
            "build built built", "burn burnt burnt", "buy bought bought", "catch caught caught",
            "choose chose chosen", "cling clung clung", "come came come", "cost cost cost", "creep crept crept",
            "cut cut cut", "deal dealt dealt", "dig dug dug", "draw drew drawn", "dream dreamt dreamt",
            "drink drank drunk", "drive drove driven", "eat ate eaten", "fall fell fallen", "feed fed fed",
            "feel felt felt", "fight fought fought", "find found found", "flee fled fled", "fly flew flown",
            "forbid forbade forbidden", "forget forgot forgotten", "forgive forgave forgiven", "freeze froze frozen",
            "get got gotten", "give gave given", "go went gone", "grind ground ground", "grow grew grown",
            "hang hung hung", "hear heard heard", "hide hid hidden", "hit hit hit", "hold held held",
            "hurt hurt hurt", "keep kept kept", "kneel knelt knelt", "know knew known", "lay laid laid",
            "lead led led", "leap leapt leapt", "leave left left", "lend lent lent", "let let let", "lie lay lain",
            "light lit lit", "lose lost lost", "make made made", "mean meant meant", "meet met met",
            "pay paid paid", "put put put", "quit quit quit", "read read read", "ride rode ridden",
            "ring rang rung", "rise rose risen", "run ran run", "say said said", "see saw seen",
            "seek sought sought", "sell sold sold", "send sent sent", "set set set", "sew sewed sewn",
            "shake shook shaken", "shine shone shone", "shoot shot shot", "show showed shown",
            "shrink shrank shrunk", "shut shut shut", "sing sang sung", "sink sank sunk", "sit sat sat",
            "sleep slept slept", "slide slid slid", "speak spoke spoken", "spend spent spent", "spin spun spun",
            "split split split", "spread spread spread", "stand stood stood", "steal stole stolen",
            "stick stuck stuck", "sting stung stung", "stink stank stunk", "strike struck struck",
            "swear swore sworn", "sweep swept swept", "swim swam swum", "swing swung swung", "take took taken",
            "teach taught taught", "tear tore torn", "tell told told", "think thought thought",
            "throw threw thrown", "understand understood understood", "wake woke woken", "wear wore worn",
            "weave wove woven", "weep wept wept", "win won won", "wind wound wound", "write wrote written",
        ]
        for line in verbs {
            let forms = line.split(separator: " ").map(String.init)
            for form in forms.dropFirst() where form != forms[0] && table[form] == nil && !_EnglishTagging.verbs.contains(form) { table[form] = forms[0] }
        }
        return table
    }()

    /// Irregular plurals and their singulars.
    static let irregularNouns: [String: String] = [
        "men": "man", "women": "woman", "children": "child", "feet": "foot", "teeth": "tooth", "mice": "mouse",
        "geese": "goose", "people": "person", "oxen": "ox", "lives": "life", "wives": "wife", "knives": "knife",
        "leaves": "leaf", "halves": "half", "wolves": "wolf", "shelves": "shelf", "thieves": "thief",
        "loaves": "loaf", "data": "datum", "criteria": "criterion", "phenomena": "phenomenon",
        "potatoes": "potato", "tomatoes": "tomato", "heroes": "hero", "echoes": "echo", "vetoes": "veto",
    ]
    /// Words ending in -ing that are nouns, not verbs.
    static let ingNouns: Set<String> = [
        "morning", "evening", "thing", "king", "ring", "spring", "wing", "ceiling", "nothing", "something",
        "anything", "everything", "pudding", "sibling", "darling", "earring", "offspring", "string", "sing",
        "bring", "sting", "swing", "cling", "fling", "ping", "duckling", "lightning", "awning", "inning",
    ]

    static let fWords: Set<String> = ["calf", "elf", "scarf", "self", "sheaf", "dwarf", "hoof", "wharf"]

    // MARK: Lexical classes

    /// The lexical class of each word of one sentence, by its neighbours.
    static func lexicalClasses(_ words: [Word]) -> [NLTag] {
        var tags = words.map { initialClass($0) }
        for index in words.indices {
            let word = words[index].lower
            let previous = index > 0 ? words[index - 1].lower : nil
            let previousTag = index > 0 ? tags[index - 1] : nil
            let next = index + 1 < words.count ? words[index + 1].lower : nil
            let nextIsVerbLike = next.map { verbs.contains($0) || verbs.contains(stripVerb($0)) } ?? false
            switch word {
            case "to":
                // An infinitive's to is a particle.
                if let next, verbs.contains(next) || auxiliaries.contains(next) { tags[index] = .particle }
            case "that":
                if previousTag == .verb || previousTag == .noun && nextIsVerbLike == false && next.map(subjects.contains) == true {
                    tags[index] = .conjunction
                } else if next == nil || nextIsVerbLike || auxiliaries.contains(next ?? "") {
                    tags[index] = .pronoun
                }
            case "her", "his":
                // A possessive before a noun or adjective is a determiner; otherwise a pronoun.
                let nextClass = index + 1 < words.count ? initialClass(words[index + 1]) : nil
                tags[index] = nextClass == .noun || nextClass == .adjective || nextClass == .number ? .determiner : .pronoun
            case "up", "out", "off", "down", "away", "over":
                if previousTag == .verb, next == nil || prepositions.contains(next ?? "") {
                    tags[index] = .particle
                }
            default:
                break
            }
            guard tags[index] == .noun || tags[index] == .verb || tags[index] == .adjective else { continue }
            let afterDeterminer = previousTag == .determiner || previousTag == .adjective && index >= 2 && tags[index - 2] == .determiner
            let afterModal = previous.map { modals.contains($0) } == true || previousTag == .particle && previous == "to"
            let afterSubject = previous.map { subjects.contains($0) } == true
            if word.hasSuffix("ing"), !ingNouns.contains(word), !adjectives.contains(word), verbs.contains(stripVerb(word)) {
                tags[index] = afterDeterminer ? .noun : .verb
            } else if afterModal, verbs.contains(word) {
                tags[index] = .verb
            } else if afterDeterminer || previousTag == .adjective, tags[index] == .verb {
                // A word that is a noun or a verb after a determiner or adjective is the noun.
                tags[index] = .noun
            } else if previousTag == .noun, tags[index] == .noun, word.hasSuffix("s"), verbs.contains(stripVerb(word)) {
                // A noun followed by a verb's -s form: the fox jumps.
                tags[index] = .verb
            } else if afterSubject, verbs.contains(word) || verbs.contains(stripVerb(word)) {
                tags[index] = .verb
            } else if previous.map(beForms.contains) == true, word.hasSuffix("ed") {
                tags[index] = .verb
            } else if tags[index] == .adjective, next == nil, previousTag == .determiner {
                tags[index] = .noun
            }
        }
        return tags
    }

    static func initialClass(_ word: Word) -> NLTag {
        let lower = word.lower
        if let first = lower.unicodeScalars.first, first.properties.numericType != nil { return .number }
        if numbers.contains(lower) { return .number }
        if lower.hasSuffix("n't") { return .verb }
        if particles.contains(lower) { return .particle }
        if auxiliaries.contains(lower) { return .verb }
        if determiners.contains(lower) { return .determiner }
        if pronouns.contains(lower) { return .pronoun }
        if prepositions.contains(lower) { return .preposition }
        if conjunctions.contains(lower) { return .conjunction }
        if interjections.contains(lower) { return .interjection }
        if adjectives.contains(lower) { return .adjective }
        if adverbs.contains(lower) { return .adverb }
        if verbs.contains(lower) { return .verb }
        if irregular[lower].map(verbs.contains) == true || lower == "'s" { return .verb }
        // A capitalized word inside a sentence is a proper noun.
        if !word.sentenceStart, word.text.first?.isUppercase == true { return .noun }
        for suffix in ["tion", "sion", "ment", "ness", "ity", "ship", "ism", "ance", "ence", "hood", "dom"] where lower.hasSuffix(suffix) {
            return .noun
        }
        if lower.hasSuffix("ly"), lower.count > 4 { return .adverb }
        for suffix in ["able", "ible", "ful", "ous", "ive", "less", "ical", "ish", "ary", "ic", "al"] where lower.hasSuffix(suffix) && lower.count > suffix.count + 2 {
            return .adjective
        }
        if lower.hasSuffix("ed"), lower.count > 4 { return .verb }
        if lower.hasSuffix("ize") || lower.hasSuffix("ise") || lower.hasSuffix("ify") || lower.hasSuffix("ate") { return .verb }
        if !lower.hasSuffix("s"), verbs.contains(stripVerb(lower)) { return .verb }
        if adjectives.contains(stripComparison(lower)) { return .adjective }
        return .noun
    }

    // MARK: Lemmas

    static func lemma(_ word: Word, lexicalClass: NLTag) -> String {
        let lower = word.lower
        let keepCase = lexicalClass == .noun && !word.sentenceStart && word.text.first?.isUppercase == true
        if keepCase { return word.text }
        if lower.hasSuffix("n't") {
            let stem = String(lower.dropLast(3))
            return ["ca": "can", "wo": "will", "sha": "shall"][stem] ?? irregular[stem] ?? stem
        }
        switch lexicalClass {
        case .verb: return stripVerb(lower)
        case .noun: return singular(lower)
        case .adjective, .adverb:
            if adjectives.contains(lower) && irregular[lower] == nil { return lower }
            return irregular[lower] ?? stripComparison(lower)
        default: return lower
        }
    }

    static func isVowel(_ c: Character) -> Bool { "aeiou".contains(c) }

    /// A verb's base form: going → go, running → run, making → make, tried → try, watches → watch.
    static func stripVerb(_ word: String) -> String {
        if verbs.contains(word) { return word }
        if let known = irregular[word] { return known }
        func base(_ stem: String) -> String {
            if verbs.contains(stem) { return stem }
            if verbs.contains(stem + "e") { return stem + "e" }
            let chars = Array(stem)
            if chars.count >= 3, chars[chars.count - 1] == chars[chars.count - 2], !"lsz".contains(chars.last!) {
                return String(chars.dropLast())
            }
            return stem
        }
        if word.hasSuffix("ying"), word.count > 5 { return base(String(word.dropLast(3))) }
        if word.hasSuffix("ing"), word.count > 4 { return base(String(word.dropLast(3))) }
        if word.hasSuffix("ied"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ed"), word.count > 3 {
            let stem = String(word.dropLast(2))
            if verbs.contains(stem + "e") || stem.hasSuffix("at") || stem.hasSuffix("iz") || stem.hasSuffix("ur") { return verbs.contains(stem) ? stem : stem + "e" }
            return base(stem)
        }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        for ending in ["ches", "shes", "sses", "xes", "zes", "oes"] where word.hasSuffix(ending) { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 2 { return String(word.dropLast()) }
        return word
    }

    /// A noun's singular: cats → cat, boxes → box, cities → city, wolves → wolf.
    static func singular(_ word: String) -> String {
        if let known = irregularNouns[word] { return known }
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ves") {
            let stem = String(word.dropLast(3))
            if fWords.contains(stem + "f") { return stem + "f" }
        }
        for ending in ["ches", "shes", "sses", "xes", "zes"] where word.hasSuffix(ending) { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us"), !word.hasSuffix("is"), word.count > 3 {
            return String(word.dropLast())
        }
        return word
    }

    /// An adjective's plain form: bigger → big, happiest → happy, nicer → nice.
    static func stripComparison(_ word: String) -> String {
        for ending in ["est", "er"] where word.hasSuffix(ending) && word.count > ending.count + 2 {
            let stem = String(word.dropLast(ending.count))
            if adjectives.contains(stem) { return stem }
            if adjectives.contains(stem + "e") { return stem + "e" }
            if stem.hasSuffix("i"), adjectives.contains(String(stem.dropLast()) + "y") { return String(stem.dropLast()) + "y" }
            let chars = Array(stem)
            if chars.count >= 3, chars[chars.count - 1] == chars[chars.count - 2], adjectives.contains(String(chars.dropLast())) {
                return String(chars.dropLast())
            }
        }
        return word
    }

    // MARK: Names

    static let titles: Set<String> = ["mr", "mrs", "ms", "miss", "dr", "prof", "sir", "madam", "lord", "lady", "president", "senator", "judge", "captain", "uncle", "aunt"]
    static let givenNames: Set<String> = [
        "james", "john", "robert", "michael", "william", "david", "richard", "joseph", "thomas", "charles",
        "christopher", "daniel", "matthew", "anthony", "mark", "steven", "paul", "andrew", "joshua", "kevin",
        "brian", "george", "timothy", "ronald", "jason", "jeffrey", "ryan", "jacob", "gary", "eric", "jonathan",
        "stephen", "larry", "justin", "scott", "brandon", "benjamin", "samuel", "frank", "gregory", "alexander",
        "patrick", "jack", "dennis", "tyler", "aaron", "henry", "adam", "peter", "nathan", "zachary", "kyle",
        "noah", "ethan", "jeremy", "christian", "sean", "austin", "carl", "arthur", "lawrence", "jordan", "jesse",
        "bryan", "billy", "bruce", "gabriel", "logan", "albert", "willie", "alan", "eugene", "russell", "vincent",
        "philip", "bobby", "johnny", "louis", "harry", "liam", "lucas", "oliver", "leo", "max", "sam", "tom", "tim",
        "mary", "patricia", "jennifer", "linda", "elizabeth", "barbara", "susan", "jessica", "sarah", "karen",
        "lisa", "nancy", "betty", "margaret", "sandra", "ashley", "kimberly", "emily", "donna", "michelle",
        "carol", "amanda", "dorothy", "melissa", "deborah", "stephanie", "rebecca", "sharon", "laura", "cynthia",
        "kathleen", "amy", "angela", "shirley", "anna", "brenda", "pamela", "emma", "nicole", "helen", "samantha",
        "katherine", "christine", "debra", "rachel", "carolyn", "janet", "catherine", "maria", "heather", "diane",
        "ruth", "julie", "olivia", "joyce", "virginia", "victoria", "kelly", "lauren", "christina", "joan",
        "evelyn", "judith", "megan", "andrea", "cheryl", "hannah", "jacqueline", "martha", "gloria", "teresa",
        "ann", "sara", "madison", "frances", "kathryn", "janice", "jean", "abigail", "alice", "julia", "judy",
        "sophia", "grace", "denise", "amber", "doris", "marilyn", "danielle", "beverly", "isabella", "theresa",
        "diana", "natalie", "brittany", "charlotte", "marie", "kayla", "alexis", "lori", "ava", "mia", "chloe",
        "zoe", "lily", "ella", "jane", "kate", "tim", "steve", "bob", "bill", "mike", "joe", "jim", "dan", "ben",
        "alex", "chris", "pat", "jamie", "taylor", "casey", "riley", "morgan", "avery", "quinn", "corey",
    ]
    static let places: Set<String> = [
        "afghanistan", "albania", "algeria", "argentina", "armenia", "australia", "austria", "bangladesh",
        "belgium", "bolivia", "brazil", "bulgaria", "cambodia", "cameroon", "canada", "chile", "china",
        "colombia", "croatia", "cuba", "cyprus", "denmark", "ecuador", "egypt", "england", "estonia", "ethiopia",
        "europe", "africa", "asia", "america", "antarctica", "finland", "france", "georgia", "germany", "ghana",
        "greece", "guatemala", "haiti", "honduras", "hungary", "iceland", "india", "indonesia", "iran", "iraq",
        "ireland", "israel", "italy", "jamaica", "japan", "jordan", "kenya", "korea", "kuwait", "laos", "latvia",
        "lebanon", "libya", "lithuania", "luxembourg", "madagascar", "malaysia", "mexico", "mongolia", "morocco",
        "nepal", "netherlands", "nicaragua", "nigeria", "norway", "pakistan", "panama", "paraguay", "peru",
        "philippines", "poland", "portugal", "qatar", "romania", "russia", "scotland", "senegal", "serbia",
        "singapore", "slovakia", "slovenia", "somalia", "spain", "sudan", "sweden", "switzerland", "syria",
        "taiwan", "thailand", "tunisia", "turkey", "uganda", "ukraine", "uruguay", "venezuela", "vietnam",
        "wales", "yemen", "zambia", "zimbabwe", "alabama", "alaska", "arizona", "arkansas", "california",
        "colorado", "connecticut", "delaware", "florida", "hawaii", "idaho", "illinois", "indiana", "iowa",
        "kansas", "kentucky", "louisiana", "maine", "maryland", "massachusetts", "michigan", "minnesota",
        "mississippi", "missouri", "montana", "nebraska", "nevada", "ohio", "oklahoma", "oregon",
        "pennsylvania", "tennessee", "texas", "utah", "vermont", "washington", "wisconsin", "wyoming",
        "london", "paris", "berlin", "madrid", "rome", "tokyo", "beijing", "shanghai", "moscow", "sydney",
        "melbourne", "toronto", "vancouver", "montreal", "chicago", "boston", "seattle", "denver", "dallas",
        "houston", "miami", "atlanta", "phoenix", "philadelphia", "detroit", "cupertino", "brooklyn",
        "manhattan", "dublin", "amsterdam", "brussels", "vienna", "prague", "budapest", "warsaw", "lisbon",
        "athens", "istanbul", "cairo", "dubai", "mumbai", "delhi", "bangkok", "seoul", "hong", "kong", "osaka",
        "kyoto", "stockholm", "oslo", "copenhagen", "helsinki", "zurich", "geneva", "munich", "milan", "venice",
        "florence", "barcelona", "edinburgh", "manchester", "liverpool", "oxford", "cambridge", "northbrook",
        "york", "jersey", "zealand", "angeles", "francisco", "diego", "vegas", "orleans", "carolina", "dakota",
    ]
    static let organizationWords: Set<String> = [
        "inc", "corp", "corporation", "company", "co", "ltd", "llc", "plc", "gmbh", "university", "college",
        "institute", "bank", "group", "foundation", "association", "agency", "ministry", "department",
        "airlines", "motors", "technologies", "labs", "systems", "industries", "society", "council", "committee",
        "apple", "google", "microsoft", "amazon", "netflix", "facebook", "meta", "ibm", "intel", "nasa", "fbi",
        "un", "nato", "unicef", "anthropic",
    ]

    /// Each word's name type, or nil where it is no name.
    static func nameTypes(_ words: [Word]) -> [NLTag?] {
        var types = [NLTag?](repeating: nil, count: words.count)
        func capitalized(_ i: Int) -> Bool { words[i].text.first?.isUppercase == true }
        var index = 0
        while index < words.count {
            let closedClass = [determiners, pronouns, prepositions, conjunctions, interjections, auxiliaries, adverbs].contains { $0.contains(words[index].lower) }
            guard capitalized(index), !closedClass || organizationWords.contains(words[index].lower),
                  !titles.contains(words[index].lower) || index + 1 >= words.count || !capitalized(index + 1) else {
                index += 1
                continue
            }
            // A run of capitalized words is one name.
            var end = index
            while end + 1 < words.count, capitalized(end + 1) { end += 1 }
            let run = words[index...end].map(\.lower)
            let afterTitle = index > 0 && titles.contains(words[index - 1].lower)
            let startsSentence = words[index].sentenceStart
            var type: NLTag?
            if run.contains(where: organizationWords.contains) {
                type = .organizationName
            } else if afterTitle || givenNames.contains(run[0]) {
                type = .personalName
            } else if run.contains(where: places.contains) || index > 0 && ["in", "from", "to", "near", "at"].contains(words[index - 1].lower) && !startsSentence {
                type = .placeName
            } else if !startsSentence || end > index {
                type = .personalName
            }
            if startsSentence, type == .personalName, !givenNames.contains(run[0]), !afterTitle, end == index { type = nil }
            if let type { for i in index...end { types[i] = type } }
            index = end + 1
        }
        return types
    }

    // MARK: Sentiment

    static let positive: [String: Double] = [
        "good": 1.9, "great": 3.1, "excellent": 3.2, "amazing": 2.8, "awesome": 3.1, "fantastic": 2.9,
        "wonderful": 2.7, "love": 3.2, "loved": 2.9, "loves": 2.7, "like": 1.5, "liked": 1.6, "enjoy": 2.2,
        "enjoyed": 2.3, "happy": 2.7, "glad": 2.0, "nice": 1.8, "beautiful": 2.9, "best": 3.2, "better": 1.9,
        "perfect": 2.7, "fun": 2.3, "delicious": 2.7, "lovely": 2.8, "pleasant": 2.3, "helpful": 1.8,
        "brilliant": 2.8, "superb": 3.1, "outstanding": 3.0, "favorite": 2.0, "favourite": 2.0, "recommend": 1.5,
        "thanks": 1.9, "thank": 1.5, "pleased": 1.9, "impressive": 2.3, "satisfied": 1.8, "cool": 1.3,
        "friendly": 2.2, "clean": 1.7, "fast": 1.0, "easy": 1.9, "comfortable": 1.5, "beauty": 2.8, "win": 2.8,
        "success": 2.7, "successful": 2.8, "joy": 2.8, "glorious": 2.9, "incredible": 2.5, "positive": 2.6,
        "fine": 0.8, "calm": 1.3, "safe": 1.9, "smart": 1.7, "kind": 2.4, "sweet": 2.0, "fresh": 1.3,
        "exciting": 2.2, "excited": 1.8, "proud": 2.1, "hope": 1.9, "yay": 2.4, "wow": 2.8, "charming": 2.5,
    ]
    static let negative: [String: Double] = [
        "bad": -2.5, "terrible": -2.1, "awful": -2.0, "horrible": -2.5, "hate": -2.7, "hated": -3.2,
        "worst": -3.1, "worse": -2.1, "poor": -2.1, "sad": -2.1, "angry": -2.3, "annoying": -1.7,
        "disappointing": -2.2, "disappointed": -2.3, "boring": -1.3, "broken": -2.1, "ugly": -2.3,
        "slow": -1.0, "dirty": -1.9, "rude": -2.0, "problem": -1.7, "problems": -1.7, "fail": -2.5,
        "failed": -2.3, "failure": -2.3, "wrong": -2.1, "useless": -1.8, "waste": -1.8, "sick": -1.7,
        "pain": -2.3, "painful": -2.4, "hurt": -2.4, "fear": -2.2, "scary": -2.2, "afraid": -2.2,
        "unhappy": -1.8, "upset": -1.6, "lonely": -1.6, "cold": -0.5, "lose": -1.3, "lost": -1.3,
        "never": -0.5, "crap": -1.6, "sucks": -1.5, "stupid": -2.4, "mess": -1.5, "nasty": -2.6, "gross": -2.1,
        "expensive": -1.0, "dislike": -1.6, "unfortunately": -1.5, "sorry": -0.3, "cry": -2.1, "dead": -3.3,
        "die": -2.9, "kill": -3.7, "evil": -3.4, "disgusting": -2.4, "mediocre": -1.0, "bland": -1.2,
    ]
    static let negators: Set<String> = ["not", "n't", "no", "never", "nothing", "nobody", "none", "neither", "nor", "hardly", "without"]
    static let intensifiers: [String: Double] = [
        "very": 0.3, "really": 0.3, "extremely": 0.4, "so": 0.3, "incredibly": 0.4, "absolutely": 0.4, "totally": 0.3,
        "quite": 0.15, "pretty": 0.15, "slightly": -0.3, "somewhat": -0.2, "barely": -0.4,
    ]

    /// A sentence's or paragraph's sentiment, -1 (negative) to 1 (positive), to one decimal.
    static func sentiment(_ text: String) -> String {
        let words = _Segmenter.words(in: text).map { text[$0.range].lowercased() }
        var total = 0.0
        for (index, word) in words.enumerated() {
            let stem = word.hasSuffix("n't") ? "n't" : word
            guard var value = positive[stem] ?? negative[stem] else { continue }
            if index > 0, let boost = intensifiers[words[index - 1]] { value += value > 0 ? boost : -boost }
            let window = words[Swift.max(0, index - 3)..<index]
            if window.contains(where: { negators.contains($0) || $0.hasSuffix("n't") }) { value *= -0.74 }
            total += value
        }
        let exclamations = Double(Swift.min(text.filter { $0 == "!" }.count, 4))
        if total != 0 { total += (total > 0 ? 0.292 : -0.292) * exclamations }
        let score = total / (total * total + 15).squareRoot()
        let rounded = (score * 10).rounded() / 10
        return rounded == 0 ? "0.0" : "\(rounded)"
    }

    // MARK: Scripts

    /// The ISO 15924 code of a word's script.
    static func script(_ text: String) -> String? {
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x0041...0x024F, 0x1E00...0x1EFF, 0xFF21...0xFF5A: return "Latn"
            case 0x0370...0x03FF, 0x1F00...0x1FFF: return "Grek"
            case 0x0400...0x052F: return "Cyrl"
            case 0x0530...0x058F: return "Armn"
            case 0x0590...0x05FF: return "Hebr"
            case 0x0600...0x06FF, 0x0750...0x077F, 0xFB50...0xFDFF, 0xFE70...0xFEFF: return "Arab"
            case 0x0900...0x097F: return "Deva"
            case 0x0980...0x09FF: return "Beng"
            case 0x0A00...0x0A7F: return "Guru"
            case 0x0A80...0x0AFF: return "Gujr"
            case 0x0B80...0x0BFF: return "Taml"
            case 0x0C00...0x0C7F: return "Telu"
            case 0x0C80...0x0CFF: return "Knda"
            case 0x0D00...0x0D7F: return "Mlym"
            case 0x0E00...0x0E7F: return "Thai"
            case 0x0E80...0x0EFF: return "Laoo"
            case 0x0F00...0x0FFF: return "Tibt"
            case 0x1000...0x109F: return "Mymr"
            case 0x10A0...0x10FF: return "Geor"
            case 0x1100...0x11FF, 0xAC00...0xD7AF, 0x3130...0x318F: return "Hang"
            case 0x1780...0x17FF: return "Khmr"
            case 0x3040...0x309F: return "Hira"
            case 0x30A0...0x30FF, 0x31F0...0x31FF: return "Kana"
            case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FA1F: return "Hani"
            case 0x0D80...0x0DFF: return "Sinh"
            case 0x1200...0x139F: return "Ethi"
            default: continue
            }
        }
        return nil
    }

    // MARK: Punctuation

    static func punctuationClass(_ text: String, afterSpace: Bool) -> NLTag {
        guard let character = text.first else { return .otherPunctuation }
        switch character {
        case ".", "!", "?", "…", "。", "！", "？": return .sentenceTerminator
        case "“", "‘", "«", "„", "‹": return .openQuote
        case "”", "’", "»", "›": return .closeQuote
        case "\"", "'": return afterSpace ? .openQuote : .closeQuote
        case "(", "[", "{": return .openParenthesis
        case ")", "]", "}": return .closeParenthesis
        case "-", "–", "—", "‒", "―": return .dash
        case "‐", "\u{2011}": return .wordJoiner
        default: return .otherPunctuation
        }
    }
}
