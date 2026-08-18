//
//  AppleWisprTests.swift
//  AppleWisprTests
//
//  Created by Tornike Gomareli on 05/08/2026.
//

import Foundation
import Testing

struct AppleWisprTests {
  @Test func hostIsAppleWispr() {
    #expect(Bundle.main.bundleIdentifier == "com.slandau.AppleWispr")
  }
}
