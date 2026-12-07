import Testing

@Test func seededGeneratorMatchesTheSplitMix64Sequence() {
    var generator = SplitMix64(seed: 0)

    #expect(generator.next() == 0xE220A8397B1DCDAF)
    #expect(generator.next() == 0x6E789E6AA1B965F4)
}
