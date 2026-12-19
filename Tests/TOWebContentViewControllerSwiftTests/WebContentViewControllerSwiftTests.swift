//
//  WebContentViewControllerSwiftTests.swift
//
//  Copyright 2018-2026 Timothy Oliver. All rights reserved.
//

import XCTest
import TOWebContentViewController

/// Verifies the library's nullability annotations hold up when used from Swift.
final class WebContentViewControllerSwiftTests: XCTestCase {

    func testHTMLStringControllerHasNoURLs() {
        let controller = WebContentViewController(htmlString: "<p>Hello</p>", baseURL: nil)
        XCTAssertNil(controller.url)
        XCTAssertNil(controller.baseURL)
    }

    func testRemoteControllerHasNoBaseURL() {
        let url = URL(string: "https://tim.dev")!
        let controller = WebContentViewController(url: url)
        XCTAssertEqual(controller.url, url)
        XCTAssertNil(controller.baseURL)
    }

    func testWebViewIsAvailableBeforeViewLoads() {
        let controller = WebContentViewController(htmlString: "<p>Hello</p>", baseURL: nil)
        XCTAssertFalse(controller.webView.isOpaque)
        XCTAssertFalse(controller.isViewLoaded)
    }
}
