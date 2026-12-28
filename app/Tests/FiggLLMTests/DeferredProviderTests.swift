import Testing
@testable import FiggLLM

@Suite struct DeferredProviderTests {
    private struct Echo: LLMProvider {
        let text: String
        func stream(_ request: LLMRequest) -> AsyncThrowingStream<String, Error> {
            AsyncThrowingStream { $0.yield(text); $0.finish() }
        }
    }

    private actor Counter {
        var count = 0
        func add() { count += 1 }
    }

    private let request = LLMRequest(model: "m", system: "", messages: [], maxTokens: 1)

    @Test func buildsTheProviderOnlyWhenARequestIsMade() async throws {
        let built = Counter()
        let provider = DeferredProvider { await built.add(); return Echo(text: "hello") }
        #expect(await built.count == 0)
        #expect(try await provider.complete(request) == "hello")
        #expect(await built.count == 1)
    }

    @Test func aLockedKeyFailsTheRequest() async {
        let provider = DeferredProvider { throw LLMError.other("locked") }
        await #expect(throws: LLMError.self) { try await provider.complete(request) }
    }
}
