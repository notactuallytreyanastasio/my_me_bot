import Testing
@testable import PocketMonsterCore

@Suite("InferenceConfig Tests")
struct InferenceConfigTests {
    @Test("Default config has reasonable values")
    func defaultConfig() {
        let config = InferenceConfig()
        #expect(config.temperature == 0.7)
        #expect(config.topP == 0.9)
        #expect(config.maxTokens == 300)
        #expect(config.repeatPenalty == 1.1)
    }

    @Test("Custom config preserves values")
    func customConfig() {
        let config = InferenceConfig(
            temperature: 0.5,
            topP: 0.8,
            maxTokens: 150,
            repeatPenalty: 1.2
        )
        #expect(config.temperature == 0.5)
        #expect(config.topP == 0.8)
        #expect(config.maxTokens == 150)
        #expect(config.repeatPenalty == 1.2)
    }

    @Test("Configs with same values are equal")
    func equality() {
        let configA = InferenceConfig(temperature: 0.5, topP: 0.9, maxTokens: 100, repeatPenalty: 1.0)
        let configB = InferenceConfig(temperature: 0.5, topP: 0.9, maxTokens: 100, repeatPenalty: 1.0)
        #expect(configA == configB)
    }
}

@Suite("PostSettings Tests")
struct PostSettingsTests {
    @Test("Default settings have review mode enabled")
    func defaultSettings() {
        let settings = PostSettings()
        #expect(settings.autoPostEnabled == false)
        #expect(settings.requireValidation == true)
    }

    @Test("Auto post settings")
    func autoPostSettings() {
        let settings = PostSettings(autoPostEnabled: true, requireValidation: false)
        #expect(settings.autoPostEnabled == true)
        #expect(settings.requireValidation == false)
    }
}

@Suite("PostValidation Tests")
struct PostValidationTests {
    @Test("Valid enum case is equal to another valid case")
    func validPost() {
        let result: PostValidation = .valid
        #expect(result == .valid)
    }

    @Test("Too long posts report character count and limit")
    func tooLongPost() {
        let validation = PostValidation.tooLong(characterCount: 350, limit: 300)
        let expected: PostValidation = .tooLong(characterCount: 350, limit: 300)
        #expect(validation == expected)
    }
}
