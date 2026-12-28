import Foundation
import SwiftUI
import Testing
@testable import SharkyAI

struct KeyLanguageTests {
    @Test func eachLanguageHasItsKeys() {
        #expect(KeyLanguage.english.letterRows[1].joined() == "asdfghjkl")
        #expect(KeyLanguage.spanish.letterRows[1].joined() == "asdfghjklñ")
        #expect(KeyLanguage.catalan.letterRows[1].joined() == "asdfghjklç")
        #expect(KeyLanguage.polish.letterRows[1].joined() == "asdfghjkl")
        for language in KeyLanguage.allCases {
            #expect(language.letterRows[0].joined() == "qwertyuiop")
            #expect(language.letterRows[2].joined() == "zxcvbnm")
        }
    }

    @Test func eachLanguageHasItsWords() {
        #expect(KeyLanguage.allCases.map(\.spaceTitle) == ["space", "espacio", "espai", "spacja"])
        #expect(KeyLanguage.allCases.map(\.returnTitle) == ["return", "intro", "retorn", "enter"])
        #expect(KeyLanguage.allCases.map(\.identifier) == ["en-US", "es-ES", "ca-ES", "pl-PL"])
        #expect(KeyLanguage.allCases.map(\.tag) == ["EN", "ES", "CA", "PL"])
        #expect(KeyLanguage.allCases.map(\.currency) == ["$", "€", "€", "zł"])
        #expect(KeyLanguage.catalan.textCodes == ["ca", "es"])
        #expect(KeyLanguage.polish.textCodes == ["pl"])
    }

    @Test func automaticFollowsTheIPhone() {
        #expect(KeyboardLanguage.automatic.resolved(preferred: ["es-ES", "en-US"]) == .spanish)
        #expect(KeyboardLanguage.automatic.resolved(preferred: ["ca-ES", "es-ES"]) == .catalan)
        #expect(KeyboardLanguage.automatic.resolved(preferred: ["pl-PL", "en-US"]) == .polish)
        #expect(KeyboardLanguage.automatic.resolved(preferred: ["et-EE"]) == .english)
        #expect(KeyboardLanguage.automatic.resolved(preferred: []) == .english)
    }

    @Test func aChosenLanguageIgnoresTheIPhone() {
        #expect(KeyboardLanguage.english.resolved(preferred: ["es-ES"]) == .english)
        #expect(KeyboardLanguage.spanish.resolved(preferred: ["en-US"]) == .spanish)
        #expect(KeyboardLanguage.catalan.resolved(preferred: ["en-US"]) == .catalan)
        #expect(KeyboardLanguage.polish.resolved(preferred: ["en-US"]) == .polish)
    }

    @Test func unknownLanguageKeepsTheOtherOptions() throws {
        let data = Data(#"{"autoCapitalize":false,"language":"klingon","topRow":["ask"]}"#.utf8)
        let options = try JSONDecoder().decode(KeyboardOptions.self, from: data)

        #expect(options.language == .automatic)
        #expect(!options.autoCapitalize)
        #expect(options.topRow == ["ask"])
    }

    @Test func savesPolish() throws {
        var options = KeyboardOptions()
        options.language = .polish

        let decoded = try JSONDecoder().decode(KeyboardOptions.self, from: JSONEncoder().encode(options))

        #expect(decoded.language == .polish)
    }

    @Test func savesCatalan() throws {
        var options = KeyboardOptions()
        options.language = .catalan

        let decoded = try JSONDecoder().decode(KeyboardOptions.self, from: JSONEncoder().encode(options))

        #expect(decoded.language == .catalan)
    }

    @Test func drawsChipsAndTiles() {
        for scheme in [ColorScheme.dark, .light] {
            let view = VStack {
                HStack {
                    KeyChip(title: "Kinder", active: true)
                    KeyChip(title: "Shorter")
                }
                StyleTile(title: "Fix", symbol: "pencil")
                    .frame(width: 88)
            }
            .environment(\.colorScheme, scheme)
            let image = ImageRenderer(content: view).uiImage

            #expect(image != nil)
            #expect((image?.size.height ?? 0) >= 32 + StyleTile<FlatInk>.height)
        }
    }
}
