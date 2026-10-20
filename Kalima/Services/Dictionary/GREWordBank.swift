import Foundation
import SwiftData
import Observation

/// A built-in starter list of words that come up often on the GRE, so you
/// don't have to type every word. "Add 10" looks each one up in the
/// dictionary, saves it as a new card, then the backfill adds roots and
/// mnemonics in the background.
@Observable
final class GREWordBank {
    static let shared = GREWordBank()
    private init() {}

    private(set) var isAdding = false
    private(set) var added = 0
    private(set) var target = 0
    private(set) var message: String? = nil

    func remaining(existing: [Word]) -> Int {
        let have = Set(existing.map { $0.term.lowercased() })
        return Self.words.filter { !have.contains($0) }.count
    }

    func addNext(_ count: Int = 10, context: ModelContext) {
        guard !isAdding else { return }
        let existing = (try? context.fetch(FetchDescriptor<Word>())) ?? []
        let have = Set(existing.map { $0.term.lowercased() })
        let batch = Array(Self.words.filter { !have.contains($0) }.prefix(count))
        guard !batch.isEmpty else {
            message = "You've added the whole GRE list."
            return
        }
        isAdding = true
        added = 0
        target = batch.count
        message = nil

        Task {
            for term in batch {
                do {
                    let lookup = try await DictionaryService.shared.lookup(term)
                    if let word = WordFactory.make(entries: lookup.entries, etymology: lookup.etymology,
                                                   enrichment: nil, tags: ["GRE"]) {
                        context.insert(word)
                        try? context.save()
                        added += 1
                    }
                } catch {
                    print("GRE list: couldn't add \(term): \(error.localizedDescription)")
                }
                try? await Task.sleep(for: .milliseconds(300))
            }
            isAdding = false
            message = "Added \(added) GRE words."
            WidgetPublisher.publish(context: context)
            await FirebaseService.shared.syncChanged(context: context)
            // Roots, mnemonics and meaning groups for the new words.
            if WordEnrichmentService.shared.isConfigured {
                EnrichmentBackfill.shared.start(context: context)
            }
        }
    }

    /// High-frequency GRE words (~439), roughly most-common first within each block.
    static let words: [String] = [
        // Core set
        "abate", "aberrant", "abstain", "acumen", "admonish", "aesthetic", "alacrity", "ambiguous",
        "ameliorate", "anachronism", "anomaly", "antipathy", "apathy", "appease", "arbitrary", "arcane",
        "arduous", "articulate", "ascetic", "assuage", "audacious", "austere", "banal", "belie",
        "benign", "bolster", "bombastic", "boorish", "burgeon", "cacophony", "candor", "capricious",
        "castigate", "catalyst", "caustic", "censure", "chicanery", "circumspect", "cogent", "commensurate",
        "complacent", "conciliatory", "condone", "confound", "conundrum", "corroborate", "credulous", "culpable",
        "cursory", "dearth", "debunk", "decorum", "deference", "deleterious", "demur", "denigrate",
        "deride", "desultory", "diatribe", "didactic", "diffident", "digress", "dilatory", "diligent",
        "disparate", "dissemble", "dogmatic", "eclectic", "efficacy", "effrontery", "elicit", "eloquent",
        "embellish", "empirical", "emulate", "endemic", "enervate", "enigma", "ephemeral", "equivocal",
        "erudite", "esoteric", "eulogy", "exacerbate", "exculpate", "exigent", "exonerate", "expedient",
        "extol", "facetious", "fallacious", "fastidious", "fervent", "flagrant", "foment", "frugal",
        "garrulous", "gregarious", "guile", "gullible", "hackneyed", "harangue", "hegemony", "heterogeneous",
        "hubris", "iconoclast", "idiosyncratic", "impassive", "impecunious", "imperturbable", "impetuous", "implacable",
        "inchoate", "incorrigible", "indolent", "ineffable", "inexorable", "ingenuous", "innocuous", "insipid",
        "intransigent", "intrepid", "inundate", "invective", "irascible", "laconic", "laud", "lethargic",
        "levity", "loquacious", "lucid", "magnanimous", "malleable", "maverick", "mendacious", "meticulous",
        "misanthrope", "mitigate", "mollify", "morose", "mundane", "nefarious", "neophyte", "obdurate",
        "obsequious", "obstinate", "obviate", "officious", "onerous", "opaque", "ostentatious", "paradigm",
        "paragon", "partisan", "paucity", "pedantic", "penchant", "penury", "perfidious", "perfunctory",
        "pernicious", "perspicacious", "phlegmatic", "placate", "platitude", "plethora", "polemic", "pragmatic",
        "precipitate", "prevaricate", "pristine", "probity", "proclivity", "prodigal", "profligate", "propensity",
        "propitiate", "prosaic", "proscribe", "provincial", "prudent", "pugnacious", "quiescent", "quixotic",
        "rancor", "recalcitrant", "recondite", "refute", "relegate", "reprobate", "repudiate", "rescind",
        "reticent", "reverent", "sagacious", "salubrious", "sanguine", "sardonic", "scrupulous", "soporific",
        "sporadic", "spurious", "squander", "stoic", "strident", "substantiate", "superfluous", "surreptitious",
        "sycophant", "tacit", "taciturn", "tenacious", "tirade", "torpor", "tractable", "transient",
        "trenchant", "truculent", "ubiquitous", "undermine", "upbraid", "vacillate", "venerate", "veracity",
        "verbose", "vilify", "vindicate", "virulent", "vitriolic", "volatile", "wary", "zealot",
        // Second wave
        "abjure", "abscond", "accolade", "acerbic", "adulation", "adulterate", "alleviate", "amalgamate",
        "ambivalent", "amenable", "anodyne", "antithesis", "apocryphal", "approbation", "arrogate", "assiduous",
        "attenuate", "avarice", "axiomatic", "beguile", "blithe", "bucolic", "buttress", "calumny",
        "capitulate", "chary", "churlish", "clamor", "coalesce", "cognizant", "complaisant", "compunction",
        "concomitant", "conflagration", "contrite", "convoluted", "copious", "craven", "debacle", "decry",
        "deprecate", "derivative", "diffuse", "disabuse", "discordant", "discrete", "disingenuous", "disinterested",
        "disparage", "dispassionate", "dissonance", "divergent", "duplicity", "ebullient", "edify", "efface",
        "egregious", "elegy", "elucidate", "encomium", "enmity", "epitome", "equanimity", "eschew",
        "estimable", "evanescent", "exhaustive", "exorbitant", "expiate", "extant", "extraneous", "fatuous",
        "fawning", "feckless", "fecund", "felicitous", "fickle", "florid", "forbearance", "fortuitous",
        "fractious", "furtive", "gainsay", "galvanize", "gauche", "germane", "grandiloquent", "gratuitous",
        "harbinger", "hyperbole", "idolatrous", "ignominious", "imbroglio", "immutable", "impair", "impasse",
        "impervious", "implicit", "importune", "impudent", "inane", "incipient", "indefatigable", "indigenous",
        "indignant", "inimical", "insouciant", "intractable", "inveterate", "irreverent", "jocular", "judicious",
        "juxtapose", "lachrymose", "languid", "largess", "lassitude", "latent", "lionize", "lugubrious",
        "maladroit", "malign", "maudlin", "mercurial", "minatory", "misnomer", "munificent", "myopic",
        "nascent", "nebulous", "nonchalant", "noxious", "obfuscate", "obloquy", "obsolete", "occlude",
        "odious", "oscillate", "panache", "panegyric", "pariah", "parsimonious", "pellucid", "pejorative",
        "penitent", "peripatetic", "permeate", "peruse", "philistine", "piety", "pithy", "plaudit",
        "polarize", "portent", "precarious", "precocious", "presumptuous", "pretentious", "prolific", "propriety",
        "protean", "puerile", "punctilious", "querulous", "quotidian", "rarefied", "rebuke",
        "redolent", "refractory", "remonstrate", "renege", "replete", "reproach", "resolute", "restive",
        "saturnine", "rhetoric", "sacrosanct", "salient", "satiate", "savant", "sedulous", "solicitous",
        "specious", "staid", "stolid", "stymie", "sophistry", "subside", "supplant", "tenuous",
        "timorous", "tortuous", "travesty", "turpitude", "unalloyed", "unassailable", "unwitting", "urbane",
        "venal", "veneer", "vex", "vicissitude", "vituperate", "vociferous", "wanton", "winsome"
    ]
}
