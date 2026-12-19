//
//  TOWebContentViewControllerTests.m
//
//  Copyright 2018-2026 Timothy Oliver. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
@import TOWebContentViewController;

// Expose some internals so they can be verified without rendering a page.
@interface TOWebContentViewController (Testing)
@property (nonatomic, strong) UIView *loadingBackgroundView;
@property (nonatomic, strong) UIActivityIndicatorView *activityIndicator;
+ (NSBundle *)resourceBundle;
- (NSString *)HTMLStringWithTemplateTagsForHTMLString:(NSString *)htmlString;
- (void)setBackgroundColorForHTMLString:(NSString *)html;
- (nullable NSURL *)socialMediaProfileURLForURL:(NSURL *)URL appName:(NSString **)appName;
- (void)presentActionViewControllerWithTitle:(NSString *)title actions:(NSArray<UIAlertAction *> *)actions;
- (void)openUniversalLinkURL:(NSURL *)URL;
@end

// Navigation actions and web views can't be configured directly, so fake the parts the controller reads.
@interface TOTestNavigationAction : WKNavigationAction
@property (nonatomic, strong) NSURLRequest *testRequest;
@property (nonatomic, assign) WKNavigationType testNavigationType;
@end

@implementation TOTestNavigationAction
- (NSURLRequest *)request { return self.testRequest; }
- (WKNavigationType)navigationType { return self.testNavigationType; }
@end

@interface TOTestWebView : WKWebView
@property (nonatomic, strong) NSURL *testURL;
@end

@implementation TOTestWebView
- (NSURL *)URL { return self.testURL; }
@end

// A delegate that claims to handle every link it is given.
@interface TOTestDelegate : NSObject <TOWebContentViewControllerDelegate>
@property (nonatomic, strong) NSMutableArray<NSURL *> *URLs;
@end

@implementation TOTestDelegate
- (BOOL)webContentViewController:(TOWebContentViewController *)webContentViewController
             performActionForURL:(NSURL *)URL
                   tappedAtPoint:(CGPoint)tapPoint
{
    if (!self.URLs) { self.URLs = [NSMutableArray array]; }
    [self.URLs addObject:URL];
    return YES;
}
@end

// Records URLs handed off to other apps, since there is no UIApplication in a package test bundle.
@interface TOTestWebContentViewController : TOWebContentViewController
@property (nonatomic, strong) NSMutableArray<NSURL *> *openedURLs;
@property (nonatomic, copy) NSString *sheetTitle;
@property (nonatomic, copy) NSArray<UIAlertAction *> *sheetActions;
@end

@implementation TOTestWebContentViewController
- (void)presentActionViewControllerWithTitle:(NSString *)title actions:(NSArray<UIAlertAction *> *)actions
{
    self.sheetTitle = title;
    self.sheetActions = actions;
}
- (void)openExternalURL:(NSURL *)URL
{
    if (!self.openedURLs) { self.openedURLs = [NSMutableArray array]; }
    [self.openedURLs addObject:URL];
}
@end

@interface TOWebContentViewControllerTests : XCTestCase
@end

@implementation TOWebContentViewControllerTests

#pragma mark - Helpers

- (CGFloat)whiteValueOfColor:(UIColor *)color
{
    CGFloat white = -1.0f;
    [color getWhite:&white alpha:NULL];
    return white;
}

#pragma mark - Creation

- (void)testViewControllerCreation
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"<html></html>" baseURL:nil];
    XCTAssertNotNil(vc.view);
    XCTAssertNotNil(vc.webView);
    XCTAssertEqual(vc.webView.superview, vc.view);
}

- (void)testInitialisersStoreURLs
{
    NSURL *baseURL = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSURL *fileURL = [baseURL URLByAppendingPathComponent:@"index.html"];
    TOWebContentViewController *local = [[TOWebContentViewController alloc] initWithFileURL:fileURL baseURL:baseURL];
    XCTAssertEqualObjects(local.URL, fileURL);
    XCTAssertEqualObjects(local.baseURL, baseURL);

    NSURL *remoteURL = [NSURL URLWithString:@"https://tim.dev"];
    TOWebContentViewController *remote = [[TOWebContentViewController alloc] initWithURL:remoteURL];
    XCTAssertEqualObjects(remote.URL, remoteURL);
}

#pragma mark - Templates

- (void)testTagDetection
{
    NSString *testHTML = @"<html><body>{{Greeting}}{{Greeting}}</body</html>";
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:testHTML baseURL:nil];
    vc.templateTags = @{@"Greeting" : @"Hello World!"};
    NSString *html = [vc HTMLStringWithTemplateTagsForHTMLString:testHTML];
    XCTAssertEqualObjects(html, @"<html><body>Hello World!Hello World!</body</html>");
}

- (void)testUnknownTagsAreLeftAlone
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    vc.templateTags = @{@"Known" : @"Yes"};
    NSString *html = [vc HTMLStringWithTemplateTagsForHTMLString:@"{{Unknown}} {{Known}}"];
    XCTAssertEqualObjects(html, @"{{Unknown}} Yes");
}

- (void)testReplacedValuesAreNotExpandedAgain
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    vc.templateTags = @{@"A" : @"{{B}}", @"B" : @"Nope"};
    XCTAssertEqualObjects([vc HTMLStringWithTemplateTagsForHTMLString:@"<p>{{A}}</p>"], @"<p>{{B}}</p>");
}

- (void)testCustomTagsOverrideDefaultTags
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    vc.templateTags = @{@"AppName" : @"iComics"};
    XCTAssertEqualObjects([vc HTMLStringWithTemplateTagsForHTMLString:@"{{AppName}}"], @"iComics");
}

- (void)testDefaultCurrentYearTag
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSCalendar *gregorian = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSString *year = [NSString stringWithFormat:@"%ld", (long)[gregorian component:NSCalendarUnitYear fromDate:[NSDate date]]];
    XCTAssertEqualObjects([vc HTMLStringWithTemplateTagsForHTMLString:@"{{AppCurrentYear}}"], year);
}

#pragma mark - Background Color

- (void)testBackgroundColorDetection
{
    NSString *testHTML = @"<html><body data-bgcolor=\"#000000\"></body</html>";
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:testHTML baseURL:nil];
    [vc loadViewIfNeeded];
    [vc setBackgroundColorForHTMLString:testHTML];
    XCTAssertEqualWithAccuracy([self whiteValueOfColor:vc.view.backgroundColor], 0.0f, FLT_EPSILON);
    XCTAssertEqualObjects(vc.loadingBackgroundView.backgroundColor, vc.view.backgroundColor);
}

- (void)testExplicitBackgroundColorWinsOverHTML
{
    NSString *testHTML = @"<body data-bgcolor=\"#000000\"></body>";
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:testHTML baseURL:nil];
    vc.defaultBackgroundColor = [UIColor redColor];
    [vc loadViewIfNeeded];
    [vc setBackgroundColorForHTMLString:testHTML];
    XCTAssertEqualObjects(vc.view.backgroundColor, [UIColor redColor]);
}

#pragma mark - Localization

- (void)testLocalizationsAreBundled
{
    NSBundle *bundle = [TOWebContentViewController resourceBundle];
    XCTAssertNotNil(bundle);

    NSString *path = [bundle pathForResource:@"TOWebContentViewControllerLocalizable" ofType:@"strings"
                                 inDirectory:nil forLocalization:@"de"];
    XCTAssertNotNil(path);
    NSDictionary *strings = [NSDictionary dictionaryWithContentsOfFile:path];
    XCTAssertEqualObjects(strings[@"TOWebContentViewController.Share.Cancel"], @"Abbrechen");

    path = [bundle pathForResource:@"TOWebContentViewControllerLocalizable" ofType:@"strings"
                       inDirectory:nil forLocalization:@"ja"];
    XCTAssertNotNil(path);
}

- (void)testDefaultStringsResolve
{
    NSBundle *bundle = [TOWebContentViewController resourceBundle];
    NSString *cancel = NSLocalizedStringFromTableInBundle(@"TOWebContentViewController.Share.Cancel",
                                                          @"TOWebContentViewControllerLocalizable", bundle, @"");
    XCTAssertEqualObjects(cancel, @"Cancel");
}

#pragma mark - Template Parsing

- (void)testUnclosedTemplateTagDoesNotThrow
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSString *input = @"<p>Type {{ to start a tag</p>";
    NSString *html = nil;
    XCTAssertNoThrow(html = [vc HTMLStringWithTemplateTagsForHTMLString:input]);
    XCTAssertEqualObjects(html, input);
}

- (void)testUnclosedTemplateTagStillReplacesLaterTags
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    vc.templateTags = @{@"Name" : @"Tim"};
    NSString *html = nil;
    XCTAssertNoThrow(html = [vc HTMLStringWithTemplateTagsForHTMLString:@"function f() {{ return 1; } } {{Name}}"]);
    XCTAssertEqualObjects(html, @"function f() {{ return 1; } } Tim");
}

- (void)testNilTemplateStringReturns
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    XCTestExpectation *expectation = [self expectationWithDescription:@"Template finished"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *html = [vc HTMLStringWithTemplateTagsForHTMLString:(NSString * _Nonnull)nil];
        XCTAssertEqual(html.length, 0);
        [expectation fulfill];
    });
    [self waitForExpectations:@[expectation] timeout:2.0];
}

#pragma mark - Background Color Parsing

- (void)testBackgroundColorIsParsedExactly
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [vc loadViewIfNeeded];
    [vc setBackgroundColorForHTMLString:@"<body data-bgcolor=\"#ff8000\">"];
    CGFloat r, g, b, a;
    XCTAssertTrue([vc.view.backgroundColor getRed:&r green:&g blue:&b alpha:&a]);
    XCTAssertEqualWithAccuracy(r, 1.0, 0.001);
    XCTAssertEqualWithAccuracy(g, 128.0 / 255.0, 0.001);
    XCTAssertEqualWithAccuracy(b, 0.0, 0.001);
}

- (void)testBackgroundColorAttributeNearEndOfStringDoesNotThrow
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [vc loadViewIfNeeded];
    XCTAssertNoThrow([vc setBackgroundColorForHTMLString:@"<p>data-bgcolor</p>"]);
    XCTAssertEqualObjects(vc.view.backgroundColor, [UIColor whiteColor]);
}

- (void)testInvalidBackgroundColorIsIgnored
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [vc loadViewIfNeeded];
    [vc setBackgroundColorForHTMLString:@"<body data-bgcolor=\"red\"></body>"];
    XCTAssertEqualObjects(vc.view.backgroundColor, [UIColor whiteColor]);
}

#pragma mark - Loading Local Files

- (NSURL *)temporaryFileWithHTML:(NSString *)html encoding:(NSStringEncoding)encoding
{
    NSURL *folder = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *fileURL = [folder URLByAppendingPathComponent:@"index.html"];
    XCTAssertTrue([html writeToURL:fileURL atomically:YES encoding:encoding error:nil]);
    return fileURL;
}

- (void)testMissingFileKeepsDefaultBackground
{
    NSURL *folder = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSURL *fileURL = [folder URLByAppendingPathComponent:@"does-not-exist.html"];
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithFileURL:fileURL baseURL:folder];
    [vc loadViewIfNeeded];
    [vc beginAppearanceTransition:YES animated:NO];
    [vc endAppearanceTransition];
    XCTAssertEqualObjects(vc.view.backgroundColor, [UIColor whiteColor]);
}

- (void)testUTF16FileIsRead
{
    NSURL *fileURL = [self temporaryFileWithHTML:@"<body data-bgcolor=\"#ff0000\"></body>" encoding:NSUTF16StringEncoding];
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithFileURL:fileURL
                                                                                 baseURL:fileURL.URLByDeletingLastPathComponent];
    [vc loadViewIfNeeded];
    [vc beginAppearanceTransition:YES animated:NO];
    [vc endAppearanceTransition];
    CGFloat r = 0, g = 1, b = 1, a;
    [vc.view.backgroundColor getRed:&r green:&g blue:&b alpha:&a];
    XCTAssertEqualWithAccuracy(r, 1.0, 0.001);
    XCTAssertEqualWithAccuracy(g, 0.0, 0.001);
}

#pragma mark - Title Observation

- (void)testSettingTitleFromContentAfterViewLoads
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [vc loadViewIfNeeded];
    vc.setsTitleFromContent = YES;
    vc.title = @"Before";

    [vc.webView willChangeValueForKey:@"title"];
    [vc.webView didChangeValueForKey:@"title"];
    XCTAssertEqualObjects(vc.title, vc.webView.title);
}

- (void)testDisablingTitleFromContentStopsUpdates
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    vc.setsTitleFromContent = YES;
    [vc loadViewIfNeeded];
    vc.setsTitleFromContent = NO;
    vc.title = @"Kept";

    [vc.webView willChangeValueForKey:@"title"];
    [vc.webView didChangeValueForKey:@"title"];
    XCTAssertEqualObjects(vc.title, @"Kept");
}

- (void)testTitleObserverIsRemovedOnDealloc
{
    WKWebView *webView = nil;
    __weak TOWebContentViewController *weakController = nil;
    @autoreleasepool {
        TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
        vc.setsTitleFromContent = YES;
        [vc loadViewIfNeeded];
        webView = vc.webView;
        weakController = vc;
        XCTAssertTrue(webView.observationInfo != NULL);
    }
    XCTAssertNil(weakController);
    XCTAssertTrue(webView.observationInfo == NULL);
}

#pragma mark - Web View Availability

- (void)testWebViewIsAvailableBeforeViewLoads
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    WKWebView *webView = vc.webView;
    XCTAssertNotNil(webView);
    XCTAssertFalse(vc.isViewLoaded);
    [vc loadViewIfNeeded];
    XCTAssertEqual(vc.webView, webView);
    XCTAssertEqual(webView.superview, vc.view);
    XCTAssertTrue(CGRectEqualToRect(webView.frame, vc.view.bounds));
}

#pragma mark - Link Handling

- (WKNavigationActionPolicy)policyForURL:(NSURL *)URL
                                  inPage:(NSURL *)pageURL
                              controller:(TOWebContentViewController *)vc
{
    TOTestWebView *webView = [[TOTestWebView alloc] initWithFrame:CGRectZero];
    webView.testURL = pageURL;
    TOTestNavigationAction *action = [[TOTestNavigationAction alloc] init];
    action.testRequest = [NSURLRequest requestWithURL:URL];
    action.testNavigationType = WKNavigationTypeLinkActivated;

    __block WKNavigationActionPolicy result = -1;
    [(id<WKNavigationDelegate>)vc webView:webView decidePolicyForNavigationAction:action
                          decisionHandler:^(WKNavigationActionPolicy policy) { result = policy; }];
    return result;
}

- (void)testSamePageAnchorLinksAreAllowed
{
    NSURL *page = [NSURL fileURLWithPath:@"/tmp/HTML/" isDirectory:YES];
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:page];
    NSURL *anchor = [NSURL URLWithString:@"#licenses" relativeToURL:page].absoluteURL;
    XCTAssertEqual([self policyForURL:anchor inPage:page controller:vc], WKNavigationActionPolicyAllow);

    // Also when the page itself was scrolled to an anchor already
    NSURL *otherAnchor = [NSURL URLWithString:@"#credits" relativeToURL:page].absoluteURL;
    XCTAssertEqual([self policyForURL:otherAnchor inPage:anchor controller:vc], WKNavigationActionPolicyAllow);
    XCTAssertEqual(vc.openedURLs.count, 0);
}

- (void)testDelegateCanStillInterceptAnchorLinks
{
    NSURL *page = [NSURL fileURLWithPath:@"/tmp/HTML/" isDirectory:YES];
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:page];
    TOTestDelegate *delegate = [[TOTestDelegate alloc] init];
    vc.delegate = delegate;
    NSURL *anchor = [NSURL URLWithString:@"#licenses" relativeToURL:page].absoluteURL;
    XCTAssertEqual([self policyForURL:anchor inPage:page controller:vc], WKNavigationActionPolicyCancel);
    XCTAssertEqualObjects(delegate.URLs, @[anchor]);
}

- (void)testLinksToOtherPagesAreStillCancelled
{
    NSURL *page = [NSURL fileURLWithPath:@"/tmp/HTML/" isDirectory:YES];
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:page];
    NSURL *otherPage = [NSURL URLWithString:@"other.html#top" relativeToURL:page].absoluteURL;
    XCTAssertEqual([self policyForURL:otherPage inPage:page controller:vc], WKNavigationActionPolicyCancel);
    XCTAssertEqual(vc.openedURLs.count, 0);
}

- (void)testMailAndPhoneLinksAreOpened
{
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSURL *page = [NSURL URLWithString:@"about:blank"];
    NSURL *mail = [NSURL URLWithString:@"mailto:privacy@example.com"];
    NSURL *phone = [NSURL URLWithString:@"tel:+61000000000"];
    XCTAssertEqual([self policyForURL:mail inPage:page controller:vc], WKNavigationActionPolicyCancel);
    XCTAssertEqual([self policyForURL:phone inPage:page controller:vc], WKNavigationActionPolicyCancel);
    XCTAssertEqualObjects(vc.openedURLs, (@[mail, phone]));
}

- (void)testUnknownSchemesAreNotOpened
{
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [self policyForURL:[NSURL URLWithString:@"license://"] inPage:[NSURL URLWithString:@"about:blank"] controller:vc];
    XCTAssertEqual(vc.openedURLs.count, 0);
}

#pragma mark - Social Media Links

- (void)testSocialMediaLinksMapToProfilePages
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSDictionary *expected = @{ @"twitter://TimOliverAU": @[@"https://twitter.com/TimOliverAU", @"Twitter"],
                                @"facebook://702871653072914": @[@"https://facebook.com/702871653072914", @"Facebook"],
                                @"instagram://iComicsApp": @[@"https://instagram.com/iComicsApp", @"Instagram"] };
    for (NSString *link in expected) {
        NSString *appName = nil;
        NSURL *profileURL = [vc socialMediaProfileURLForURL:[NSURL URLWithString:link] appName:&appName];
        XCTAssertEqualObjects(profileURL.absoluteString, expected[link][0]);
        XCTAssertEqualObjects(appName, expected[link][1]);
    }
}

- (void)testUnsupportedSocialMediaLinksAreIgnored
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    XCTAssertNil([vc socialMediaProfileURLForURL:[NSURL URLWithString:@"twitter://"] appName:NULL]);
    XCTAssertNil([vc socialMediaProfileURLForURL:[NSURL URLWithString:@"tweetbot://TimOliverAU"] appName:NULL]);
}

- (void)testSocialMediaLinkShowsSheetForProfile
{
    TOTestWebContentViewController *vc = [[TOTestWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSURL *link = [NSURL URLWithString:@"twitter://TimOliverAU"];
    XCTAssertEqual([self policyForURL:link inPage:[NSURL URLWithString:@"about:blank"] controller:vc], WKNavigationActionPolicyCancel);

    XCTAssertEqualObjects(vc.sheetTitle, @"https://twitter.com/TimOliverAU");
    NSArray *titles = [vc.sheetActions valueForKey:@"title"];
    XCTAssertEqual(titles.count, 3); // Open in Twitter, Show Web Page, Copy Link
    XCTAssertTrue([titles.firstObject containsString:@"Twitter"]);
    XCTAssertEqual(vc.openedURLs.count, 0);
}

#pragma mark - Dark Mode

- (UIColor *)resolvedIndicatorColorForController:(TOWebContentViewController *)vc
{
    return [vc.activityIndicator.color resolvedColorWithTraitCollection:vc.activityIndicator.traitCollection];
}

- (void)testActivityIndicatorMatchesDynamicBackgroundInDarkMode
{
    if (@available(iOS 17.0, *)) {
        TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithURL:[NSURL URLWithString:@"https://tim.dev"]];
        [vc loadViewIfNeeded];
        vc.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleDark;
        [vc.view updateTraitsIfNeeded];
        [vc.activityIndicator updateTraitsIfNeeded];

        vc.defaultBackgroundColor = [UIColor systemBackgroundColor];
        XCTAssertGreaterThan([self whiteValueOfColor:[self resolvedIndicatorColorForController:vc]], 0.9);
    }
}

- (void)testActivityIndicatorUpdatesWhenAppearanceChanges
{
    if (@available(iOS 17.0, *)) {
        TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithURL:[NSURL URLWithString:@"https://tim.dev"]];
        [vc loadViewIfNeeded];
        vc.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
        [vc.view updateTraitsIfNeeded];
        vc.defaultBackgroundColor = [UIColor systemBackgroundColor];
        XCTAssertLessThan([self whiteValueOfColor:[self resolvedIndicatorColorForController:vc]], 0.9);

        vc.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleDark;
        [vc.view updateTraitsIfNeeded];
        [vc.activityIndicator updateTraitsIfNeeded];
        XCTAssertGreaterThan([self whiteValueOfColor:[self resolvedIndicatorColorForController:vc]], 0.9);
    }
}

- (void)testClearingDefaultBackgroundColorRestoresWhite
{
    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    [vc loadViewIfNeeded];
    vc.defaultBackgroundColor = [UIColor redColor];
    vc.defaultBackgroundColor = nil;
    XCTAssertEqualObjects(vc.view.backgroundColor, [UIColor whiteColor]);
    XCTAssertEqualObjects(vc.loadingBackgroundView.backgroundColor, [UIColor whiteColor]);
}

#pragma mark - Current Year

- (void)testCurrentYearUsesGregorianCalendar
{
    // Pretend the device is set to the Japanese calendar, where it is currently a year like "8"
    NSLocale *japaneseLocale = [NSLocale localeWithLocaleIdentifier:@"ja_JP@calendar=japanese"];
    Method method = class_getClassMethod([NSLocale class], @selector(currentLocale));
    IMP originalImplementation = method_setImplementation(method, imp_implementationWithBlock(^NSLocale *(id _self) {
        return japaneseLocale;
    }));

    TOWebContentViewController *vc = [[TOWebContentViewController alloc] initWithHTMLString:@"" baseURL:nil];
    NSString *year = [vc HTMLStringWithTemplateTagsForHTMLString:@"{{AppCurrentYear}}"];
    method_setImplementation(method, originalImplementation);

    NSCalendar *gregorian = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSString *expected = [NSString stringWithFormat:@"%ld", (long)[gregorian component:NSCalendarUnitYear fromDate:[NSDate date]]];
    XCTAssertEqualObjects(year, expected);
}

@end
