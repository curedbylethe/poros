# #0003 XCTestCase.bind shadows Darwin.bind in socket recovery test.

- 2026-12-13T12:57:15Z `issue`: XCTestCase.bind shadows Darwin.bind in socket recovery test.
- 2026-12-13T12:57:55Z `attempt`: Qualify Darwin.bind in XCTest. All four tests pass. (worked)
- 2026-12-13T12:58:00Z `fix`: Darwin.bind resolves shadowing. testSocketRecoveryAndConcurrency passes.
