import BambuddyAPI
import Foundation

/// Finds the conditions in a text with fixed rules. It works in each language of the app and on each device.
struct SearchText {
    private var tokens: [String]
    private var used: Set<Int> = []
    private var conditions: [SearchCondition] = []

    static func filter(_ text: String) -> SearchFilter {
        var reader = SearchText(tokens: tokens(clean(text)))
        reader.readTimes()
        reader.readWords()
        return SearchFilter(reader.conditions)
    }

    static func clean(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
    }

    /// The text has a word such as "color", but the rules do not know the color.
    static func describesColor(_ text: String) -> Bool {
        tokens(clean(text)).contains { token in
            ["цвет", "оттен", "color", "colour", "shade", "түс"].contains(where: token.hasPrefix)
        }
    }

    /// "2ч" gives "2" and "ч". "1,5" stays one number.
    private static func tokens(_ text: String) -> [String] {
        var tokens: [String] = []
        for part in text.split(whereSeparator: { $0.isWhitespace || "\"«»“”()!?;:–—".contains($0) }) {
            let word = part.trimmingCharacters(in: CharacterSet(charactersIn: ".,-"))
            let digits = String(word.prefix { $0.isNumber || $0 == "." || $0 == "," })
            let rest = String(word.dropFirst(digits.count))
            if !digits.isEmpty, rest.hasPrefix("-") {
                // "2-3" is a range of numbers.
                tokens += [digits, "-", String(rest.dropFirst())]
            } else if !digits.isEmpty, SearchWords.unit(rest) != nil {
                tokens += [digits, rest]
            } else if !word.isEmpty {
                tokens.append(word)
            }
        }
        return tokens
    }

    // MARK: Time

    private mutating func readTimes() {
        for index in tokens.indices {
            if let minutes = SearchWords.wholeTimes[tokens[index]] {
                used.insert(index)
                addDuration(minutes, at: index)
            } else if let unit = SearchWords.unit(tokens[index]) {
                read(unit, at: index)
            }
        }
    }

    private mutating func read(_ unit: SearchWords.Unit, at index: Int) {
        var amount = 1.0
        var start = index
        // "half an hour" has a word between the number and the unit.
        for place in [index - 1, index - 2] where place >= 0 && start == index {
            if let number = Self.number(tokens[place]), place == index - 1 || ["a", "an"].contains(tokens[index - 1]) {
                amount = number
                start = place
            }
        }
        if start == index - 1, ["a", "an"].contains(tokens[start]), start > 0,
           let half = Self.number(tokens[start - 1])
        {
            amount = half
            start -= 1
        }
        used.formUnion(start ... index)
        switch unit {
        case let .minutes(size):
            let minutes = max(Int((amount * Double(size)).rounded()), 1)
            // "from 1 to 3 hours"
            if start >= 2, ["до", "to", "-"].contains(tokens[start - 1]), let first = Self.number(tokens[start - 2]) {
                used.insert(start - 2)
                conditions += [.longer(minutes: Int(first * Double(size))), .shorter(minutes: minutes)]
            } else {
                addDuration(minutes, at: start)
            }
        case let .days(size):
            conditions.append(.days(min(max(Int((amount * Double(size)).rounded()), 1), 3650)))
        }
    }

    private mutating func addDuration(_ minutes: Int, at index: Int) {
        let isLonger = tokens.indices.contains { place in
            guard SearchWords.longer.contains(tokens[place]), abs(place - index) <= 3 else { return false }
            let near = [place - 1, place + 1].filter(tokens.indices.contains).map { tokens[$0] }
            return !near.contains(where: SearchWords.negations.contains)
        }
        conditions.append(isLonger ? .longer(minutes: minutes) : .shorter(minutes: minutes))
    }

    private static func number(_ token: String) -> Double? {
        Double(token.replacingOccurrences(of: ",", with: ".")) ?? SearchWords.numbers[token]
    }

    // MARK: Words

    private mutating func readWords() {
        for index in tokens.indices where !used.contains(index) {
            let token = tokens[index]
            if let condition = SearchWords.condition(token) {
                // Two materials or two colors cannot both be true for most prints. The first one wins.
                if !conditions.contains(condition) {
                    conditions.append(condition)
                }
            } else if !SearchWords.ignored.contains(token), !SearchWords.longer.contains(token),
                      !SearchWords.negations.contains(token), !SearchWords.isOnlySign(token)
            {
                conditions.append(.word(token))
            }
        }
    }
}

/// The vocabulary in English, Russian and Kazakh.
enum SearchWords {
    enum Unit {
        case minutes(Int), days(Int)
    }

    static let wholeTimes = ["полчаса": 30, "получаса": 30]

    static let numbers: [String: Double] = [
        "half": 0.5, "жарты": 0.5, "a": 1, "an": 1, "one": 1, "один": 1, "одного": 1, "одной": 1, "одну": 1, "бір": 1,
        "полтора": 1.5, "полутора": 1.5, "two": 2, "couple": 2, "два": 2, "две": 2, "двух": 2, "пару": 2, "екі": 2,
        "three": 3, "три": 3, "трех": 3, "үш": 3, "four": 4, "четыре": 4, "четырех": 4, "төрт": 4, "five": 5,
        "пять": 5, "пяти": 5, "бес": 5, "six": 6, "шесть": 6, "шести": 6, "алты": 6, "seven": 7, "семь": 7, "семи": 7,
        "жеті": 7, "eight": 8, "восемь": 8, "восьми": 8, "сегіз": 8, "nine": 9, "девять": 9, "девяти": 9, "тоғыз": 9,
        "ten": 10, "десять": 10, "десяти": 10, "он": 10, "twelve": 12, "двенадцать": 12, "двенадцати": 12,
        "twenty": 20, "двадцать": 20, "двадцати": 20, "жиырма": 20, "thirty": 30, "тридцать": 30, "тридцати": 30,
        "отыз": 30,
    ]

    static func unit(_ token: String) -> Unit? {
        switch token {
        case "h", "hr", "hrs", "ч", "час", "часа", "часов", "часу", "часам", "hour", "hours": .minutes(60)
        case "min", "mins", "мин", "минут", "минуты", "минуту", "минута", "minute", "minutes": .minutes(1)
        case "today", "сегодня", "бүгін", "day", "days", "день", "дня", "дней", "күн", "күнде", "күнгі": .days(1)
        case "yesterday", "вчера", "кеше": .days(2)
        case "week", "weeks", "неделя", "неделю", "недели", "недель", "неделе": .days(7)
        case "month", "months", "месяц", "месяца", "месяцев", "месяце", "ай", "айда", "айдағы", "айдың": .days(30)
        case "year", "years", "год", "года", "году", "лет", "жыл", "жылы", "жылғы": .days(365)
        case _ where token.hasPrefix("сағат"): .minutes(60)
        case _ where token.hasPrefix("минут"): .minutes(1)
        case _ where token.hasPrefix("апта"): .days(7)
        default: nil
        }
    }

    static let longer: Set = [
        "дольше", "больше", "более", "свыше", "от", "минимум", "longer", "over", "more", "above", "least", "ұзақ",
        "көп", "артық", "астам", "кемінде",
    ]
    static let negations: Set = ["не", "not", "no", "емес"]

    private static let materials = [
        "pla": "PLA", "пла": "PLA", "petg": "PETG", "петг": "PETG", "петж": "PETG", "pet": "PET", "abs": "ABS",
        "абс": "ABS", "asa": "ASA", "аса": "ASA", "tpu": "TPU", "тпу": "TPU", "pa": "PA", "nylon": "PA", "нейлон": "PA",
        "нейлона": "PA", "pc": "PC", "поликарбонат": "PC", "поликарбоната": "PC", "pva": "PVA", "пва": "PVA",
        "hips": "HIPS", "pctg": "PCTG",
    ]

    private static let colors: [String: ColorFamily] = [
        "red": .red, "қызыл": .red, "orange": .orange, "yellow": .yellow, "сары": .yellow, "green": .green,
        "lime": .green, "жасыл": .green, "teal": .teal, "turquoise": .teal, "mint": .teal, "blue": .blue,
        "navy": .blue, "көк": .blue, "көгілдір": .blue, "purple": .purple, "violet": .purple, "күлгін": .purple,
        "pink": .pink, "қызғылт": .pink, "brown": .brown, "қоңыр": .brown, "black": .black, "қара": .black,
        "white": .white, "ақ": .white, "gray": .gray, "grey": .gray, "silver": .gray, "сұр": .gray,
    ]

    /// A Russian color is an adjective: the end changes. "бел" alone would also find a squirrel.
    private static let colorStems: [(String, ColorFamily)] = [
        ("красн", .red), ("бордов", .red), ("оранжев", .orange), ("желт", .yellow), ("зелен", .green),
        ("салатов", .green), ("бирюзов", .teal), ("мятн", .teal), ("син", .blue), ("голуб", .blue),
        ("фиолетов", .purple), ("сиренев", .purple), ("розов", .pink), ("коричнев", .brown), ("черн", .black),
        ("бел", .white), ("сер", .gray), ("серебрист", .gray),
    ]
    private static let endings: Set = [
        "ый", "ий", "ой", "ая", "яя", "ое", "ее", "ые", "ие", "ого", "его", "ых", "их", "ым", "им", "ую", "юю", "ому",
        "ему", "ыми", "ими", "ом", "ем", "ей",
    ]

    private static let results: [(String, SearchCondition)] = [
        ("неудач", .result(.failed)), ("брак", .result(.failed)), ("сорва", .result(.failed)),
        ("испорч", .result(.failed)), ("fail", .result(.failed)), ("сәтсіз", .result(.failed)),
        ("удачн", .result(.completed)), ("успешн", .result(.completed)), ("successful", .result(.completed)),
        ("сәтті", .result(.completed)), ("остановлен", .result(.cancelled)), ("отменен", .result(.cancelled)),
        ("cancel", .result(.cancelled)), ("stopped", .result(.cancelled)), ("тоқтат", .result(.cancelled)),
        ("избранн", .favorite), ("любим", .favorite), ("favorite", .favorite), ("favourite", .favorite),
        ("таңдаулы", .favorite),
    ]

    static func condition(_ token: String) -> SearchCondition? {
        if let material = materials[token] {
            return .material(material)
        }
        if let color = colors[token] {
            return .color(color)
        }
        for (stem, color) in colorStems
            where token.hasPrefix(stem) && endings.contains(String(token.dropFirst(stem.count)))
        {
            return .color(color)
        }
        return results.first { token.hasPrefix($0.0) }?.1
    }

    static func isOnlySign(_ token: String) -> Bool {
        !token.contains { $0.isLetter || $0.isNumber }
    }

    static let ignored = Set("""
    найди найти покажи показать где все мои моя мой мое печати печать печатей печатал напечатал напечатанные \
    напечатанная напечатано детали деталь деталей модели модель моделей вещи штуки что какие какая какой который \
    которые из на в за с со и или до для меньше быстрее менее короче чем по цвета цвет цветом пластик пластика \
    пластиком филамент филамента филаментом последний последнюю последние последняя последних прошлый прошлой \
    прошлую прошлом этот эту эта этой этом занял заняла заняли занимает времени время длились шли \
    нибудь оттенка оттенок something anything \
    find show search me all my the a an in on of from for with that which what were was is prints print printed \
    printing parts part models things made using filament color colour colored coloured less than under within up to \
    shorter below at most last past this took take takes time and or by \
    тап табу көрсет барлық менің басып шығарылған басылған бөлшек бөлшектер бөлшектерді модельдер түсті түс \
    бастап дейін аз кем соңғы өткен осы уақыт ішінде ішіндегі үшін мен және
    """.split { $0.isWhitespace }.map(String.init))
}
