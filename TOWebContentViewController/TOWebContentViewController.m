//
//  TOWebContentViewController.m
//
//  Copyright 2018-2022 Timothy Oliver. All rights reserved.
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//  OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
//  IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

#import "TOWebContentViewController.h"

#import <WebKit/WebKit.h>
#import <SafariServices/SFSafariViewController.h>

static NSString * const kTOWebContentTemplateOpenTag = @"{{";
static NSString * const kTOWebContentTemplateCloseTag = @"}}";
static NSUInteger const kTOWebContentMaximumTagLength = 36; // Including the braces
static void *TOWebContentViewControllerTitleContext = &TOWebContentViewControllerTitleContext;

@interface TOWebContentViewController () <WKNavigationDelegate,
                                            UIGestureRecognizerDelegate,
                                            UIViewControllerTransitioningDelegate>

// Views
@property (nonatomic, strong, readwrite) WKWebView *webView;
@property (nonatomic, strong) UIView *loadingBackgroundView;
@property (nonatomic, strong) UIActivityIndicatorView *activityIndicator;

// Content Information
@property (nonatomic, strong) NSString *htmlString;      // A local HTML string
@property (nonatomic, strong, readwrite) NSURL *URL;     // The original URL shown
@property (nonatomic, strong, readwrite) NSURL *baseURL; // Local files base URL

// Internal state Tracking
@property (nonatomic, assign) BOOL isLoaded;    // The initial URL has been loaded
@property (nonatomic, assign) BOOL isLocalFile; // If the supplied URL was a local file
@property (nonatomic, assign) CGPoint lastTappedPoint;

// Native template properties
@property (nonatomic, strong) NSMutableDictionary *defaultTemplateTags;

@end

@implementation TOWebContentViewController

#pragma mark - Class Lifecycle -

- (instancetype)initWithURL:(NSURL *)URL
{
    if (self = [super init]) {
        _URL = URL;
    }

    return self;
}

- (instancetype)initWithFileURL:(NSURL *)fileURL baseURL:(NSURL *)baseURL
{
    if (self = [super init]) {
        _isLocalFile = YES;
        _URL = fileURL;
        _baseURL = baseURL;
    }

    return self;
}

- (instancetype)initWithHTMLString:(NSString *)htmlString baseURL:(nullable NSURL *)baseURL
{
    if (self = [super init]) {
        _isLocalFile = YES;
        _htmlString = htmlString;
        _baseURL = baseURL;
    }

    return self;
}

- (void)dealloc
{
    if (_setsTitleFromContent) { [self removeTitleObserver]; }
}

#pragma mark - View Creation -
- (void)viewDidLoad {
    [super viewDidLoad];

    // If set, copy the default background color to the view background
    self.view.backgroundColor = self.defaultBackgroundColor ?: [UIColor whiteColor];
    
    // Add the web view (which may have already been created if it was accessed before the view loaded)
    self.webView.frame = self.view.bounds;
    [self.view addSubview:self.webView];

    // Set up the activity indicator
    self.activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleTopMargin
                                                | UIViewAutoresizingFlexibleLeftMargin
                                                | UIViewAutoresizingFlexibleRightMargin
                                                | UIViewAutoresizingFlexibleBottomMargin;
    self.activityIndicator.center = (CGPoint){CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds)};
    self.activityIndicator.hidesWhenStopped = YES;

    // Set up the background view which will be overlaid on top of the web view
    self.loadingBackgroundView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.loadingBackgroundView.backgroundColor = self.view.backgroundColor;
    self.loadingBackgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth
                                                    | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.loadingBackgroundView];
    [self.loadingBackgroundView addSubview:self.activityIndicator];
}

- (void)createTemplateDictionary
{
    // Always use the Gregorian year, since other calendars (eg, Japanese) don't suit copyright notices
    NSCalendar *gregorianCalendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSInteger currentYear = [gregorianCalendar component:NSCalendarUnitYear fromDate:[NSDate date]];

    // Load the default template tags
    self.defaultTemplateTags = [NSMutableDictionary dictionary];
    NSDictionary *mainBundleDictionary = NSBundle.mainBundle.infoDictionary;
    self.defaultTemplateTags[@"AppName"] = mainBundleDictionary[(NSString *)kCFBundleNameKey];
    self.defaultTemplateTags[@"AppVersion"] = mainBundleDictionary[@"CFBundleShortVersionString"];
    self.defaultTemplateTags[@"AppBuildNumber"] = mainBundleDictionary[(NSString *)kCFBundleVersionKey];
    self.defaultTemplateTags[@"AppCurrentYear"] = [NSString stringWithFormat:@"%ld", (long)currentYear];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    if (_isLoaded) { return; }

    // If a local file, load the HTML and pass it to the web view
    if (self.isLocalFile) {
        // Load the HTML from disk, and then pass it to the web view
        @autoreleasepool {
            NSString *fileData = self.htmlString;
            if (self.URL) { fileData = [self HTMLStringFromFileURL:self.URL]; }
            fileData = fileData ?: @"";

            [self setBackgroundColorForHTMLString:fileData];
            [self injectTagTemplateValuesIntoHTMLString:fileData
                                             completion:^(NSString *htmlData) {
                [self.webView loadHTMLString:htmlData baseURL:self.baseURL];
            }];
        }

        // Hide the web view and start showing a loading indicator
        self.loadingBackgroundView.alpha = 1.0f;
    }
    else {
        // Depending on the background color, set the activity indicator color
        [self updateActivityIndicatorForBackgroundColor];

        // Load from the website
        NSURLRequest *request = [NSURLRequest requestWithURL:self.URL];
        [self.webView loadRequest:request];

        // Hide the web view so it will fade in
        self.loadingBackgroundView.alpha = 1.0f;

        // Show the spinning icon
        [self.activityIndicator startAnimating];
    }

    // Ensure the content isn't loaded again if this is triggered by returning from another view controller
    _isLoaded = YES;
}

#pragma mark - Content Management -

- (nullable NSString *)HTMLStringFromFileURL:(NSURL *)fileURL
{
    NSString *html = [NSString stringWithContentsOfURL:fileURL encoding:NSUTF8StringEncoding error:nil];
    if (html) { return html; }

    // If the file wasn't UTF-8, let Foundation try to detect the encoding (eg, UTF-16 with a byte order mark)
    NSStringEncoding encoding = NSUTF8StringEncoding;
    return [NSString stringWithContentsOfURL:fileURL usedEncoding:&encoding error:nil];
}

- (NSString *)HTMLStringWithTemplateTagsForHTMLString:(NSString *)htmlString
{
    if (htmlString.length == 0) { return @""; }

    // Create a dictionary of default template values
    [self createTemplateDictionary];

    // Merge the default templates with the user specified ones
    NSMutableDictionary *templateTags = self.defaultTemplateTags.mutableCopy;
    if (self.templateTags) { [templateTags addEntriesFromDictionary:self.templateTags]; }

    NSRange searchRange = NSMakeRange(0, 0);
    NSString *string = htmlString;
    const NSUInteger openTagLength = kTOWebContentTemplateOpenTag.length;
    const NSUInteger closeTagLength = kTOWebContentTemplateCloseTag.length;

    while (YES) {
        // Sanity check the range of the search because it will trigger an exception out of bounds
        searchRange.length = string.length - searchRange.location;

        // Search for '{{'
        NSRange openRange = [string rangeOfString:kTOWebContentTemplateOpenTag
                                          options:NSLiteralSearch
                                            range:searchRange];
        if (openRange.location == NSNotFound) { break; } // If not found, break out of the loop

        const NSUInteger startIndex = openRange.location;
        const NSUInteger nameIndex = startIndex + openTagLength;

        // Search for the ending '}}'
        NSRange closeSearchRange = NSMakeRange(nameIndex, MIN(kTOWebContentMaximumTagLength - openTagLength,
                                                              string.length - nameIndex));
        NSRange closeRange = [string rangeOfString:kTOWebContentTemplateCloseTag
                                           options:NSLiteralSearch
                                             range:closeSearchRange];

        // Extract the key name, and see if it's a tag we support
        NSString *tagValue = nil;
        if (closeRange.location != NSNotFound) {
            NSString *tagName = [string substringWithRange:NSMakeRange(nameIndex, closeRange.location - nameIndex)];
            tagValue = templateTags[tagName];
        }

        // If it isn't (eg, it's a literal '{{' in a script), leave it untouched, and keep
        // searching from just after the '{{' so any tags following it are still found.
        if (tagValue == nil) {
            searchRange.location = nameIndex;
            continue;
        }

        // If it is, perform a replacement
        NSRange replaceRange = NSMakeRange(startIndex, (closeRange.location + closeTagLength) - startIndex);
        string = [string stringByReplacingCharactersInRange:replaceRange withString:tagValue];

        // Increment the search range for next iteration
        searchRange.location = replaceRange.location + tagValue.length;
    }

    return string;
}

- (void)injectTagTemplateValuesIntoHTMLString:(NSString *)html completion:(void (^)(NSString *))completion
{
    id block = ^{
        NSString *htmlString = nil;
        @autoreleasepool {
            htmlString = [self HTMLStringWithTemplateTagsForHTMLString:html];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ completion(htmlString); });
        htmlString = nil;
    };

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), block);
}

#pragma mark - View Management -

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context
{
    if (context != TOWebContentViewControllerTitleContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }

    // Update view controller title if we received a change alert
    self.title = self.webView.title;
}

- (void)addTitleObserver
{
    [_webView addObserver:self forKeyPath:@"title"
                  options:NSKeyValueObservingOptionNew
                  context:TOWebContentViewControllerTitleContext];
}

- (void)removeTitleObserver
{
    [_webView removeObserver:self forKeyPath:@"title" context:TOWebContentViewControllerTitleContext];
}

- (void)updateActivityIndicatorForBackgroundColor
{
    // Resolve the color on demand, so dynamic background colors (eg, for dark mode) are always matched
    UIColor *backgroundColor = self.view.backgroundColor ?: [UIColor whiteColor];
    self.activityIndicator.color = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traitCollection) {
        UIColor *resolvedColor = [backgroundColor resolvedColorWithTraitCollection:traitCollection];

        // Work out the brightness of the background color
        // https://stackoverflow.com/questions/2509443/check-if-uicolor-is-dark-or-bright
        CGFloat colorBrightness = 0.0f;
        CGFloat red = 0.0f, green = 0.0f, blue = 0.0f;
        if ([resolvedColor getRed:&red green:&green blue:&blue alpha:NULL]) {
            colorBrightness = ((red * 299.0f) + (green * 587.0f) + (blue * 114.0f)) / 1000.0f;
        }
        else {
            [resolvedColor getWhite:&colorBrightness alpha:NULL];
        }

        // If the brightness is less than half, make the indicator white, else make it gray
        return (colorBrightness < 0.5f) ? [UIColor whiteColor] : [UIColor grayColor];
    }];
}

- (void)setBackgroundColorForHTMLString:(NSString *)html
{
    // Don't set the color if the controller has a color explicitly set
    if (self.defaultBackgroundColor) { return; }

    // Try and locate a valid color attribute in the HTML string
    UIColor *color = [self backgroundColorFromHTMLString:html];
    if (!color) { return; }

    // Update the views with the new color
    self.view.backgroundColor = color;
    self.loadingBackgroundView.backgroundColor = color;

    // Refresh the loading indicator
    [self updateActivityIndicatorForBackgroundColor];
}

- (nullable UIColor *)backgroundColorFromHTMLString:(NSString *)html
{
    if (html.length == 0) { return nil; }

    // Match the format data-bgcolor="#ffffff", capturing the 6 hex digits
    static NSRegularExpression *regex = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        regex = [NSRegularExpression regularExpressionWithPattern:@"data-bgcolor\\s*=\\s*[\"']?#([0-9a-f]{6})(?![0-9a-z])"
                                                          options:NSRegularExpressionCaseInsensitive
                                                            error:nil];
    });

    NSTextCheckingResult *match = [regex firstMatchInString:html options:0 range:NSMakeRange(0, html.length)];
    if (match == nil) { return nil; }

    // Convert the hex string to a UIColor
    NSString *hexString = [html substringWithRange:[match rangeAtIndex:1]];
    unsigned long long rgbValue = 0;
    [[NSScanner scannerWithString:hexString] scanHexLongLong:&rgbValue];
    return [UIColor colorWithRed:((rgbValue & 0xFF0000) >> 16) / 255.0
                           green:((rgbValue & 0xFF00) >> 8) / 255.0
                            blue:(rgbValue & 0xFF) / 255.0
                           alpha:1.0];
}

- (void)transitionToWebView
{
    if (self.loadingBackgroundView.alpha < FLT_EPSILON) { return; }

    // Once the page has sufficiently loaded, fade in the web view
    [UIView animateWithDuration:0.4f
                          delay:0.0f
                        options:0
                     animations:^{
        self.loadingBackgroundView.alpha = 0.0f;
    } completion:^(BOOL finished) {
        [self.activityIndicator stopAnimating];
    }];
}

#pragma mark - Navigation Delegate -
- (void)webView:(WKWebView *)webView
decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler
{
    if (navigationAction.navigationType == WKNavigationTypeOther) {
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }

    NSURL *URL = navigationAction.request.URL;

    // If the delegate was set, see if it wants to handle this particular URL
    if ([self delegateDidHandleURL:URL]) {
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }

    // Let links to anchors on the current page scroll to them as normal
    if ([self isURL:URL anchorOnPageWithURL:webView.URL]) {
        decisionHandler(WKNavigationActionPolicyAllow);
        return;
    }

    // Perform any possible default actions for the URL
    [self performDefaultActionForURL:URL];

    // Always deny the web view progressing away from its initial page
    // (Other web links should be presented in a proper web view controller)
    decisionHandler(WKNavigationActionPolicyCancel);
}

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation
{
    // When loading remote sites, start showing the web view once the server has responded
    if (self.isLocalFile) { return; }
    [self transitionToWebView];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation
{
    // When loading local files, wait until the whole file has loaded before displaying
    if (!self.isLocalFile) { return; }
    [self transitionToWebView];
}

#pragma mark - URL Handling -
- (BOOL)delegateDidHandleURL:(NSURL *)URL
{
    if (URL == nil) { return NO; }
    if (![self.delegate respondsToSelector:@selector(webContentViewController:performActionForURL:tappedAtPoint:)]) {
        return NO;
    }
    return [self.delegate webContentViewController:self performActionForURL:URL tappedAtPoint:self.lastTappedPoint];
}

- (BOOL)isURL:(NSURL *)URL anchorOnPageWithURL:(nullable NSURL *)pageURL
{
    // (Compared as strings, since NSURL doesn't consistently parse fragments in URLs like "about:blank#top")
    NSString *linkString = URL.absoluteString;
    NSRange fragmentRange = [linkString rangeOfString:@"#"];
    if (fragmentRange.location == NSNotFound || pageURL == nil) { return NO; }

    // Compare both URLs without their fragments
    NSString *pageString = pageURL.absoluteString;
    NSRange pageFragmentRange = [pageString rangeOfString:@"#"];
    if (pageFragmentRange.location != NSNotFound) { pageString = [pageString substringToIndex:pageFragmentRange.location]; }
    return [[linkString substringToIndex:fragmentRange.location] isEqualToString:pageString];
}

- (void)openExternalURL:(NSURL *)URL
{
    [UIApplication.sharedApplication openURL:URL options:@{} completionHandler:nil];
}

- (void)performDefaultActionForURL:(NSURL *)URL
{
    if (URL == nil) { return; }

    // Depend on the scheme, perform a variety of default actions
    NSString *scheme = URL.scheme.lowercaseString;

    // Show an SFSafariViewController for web pages
    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        [self presentWebSiteSheetWithURL:URL];
    }
    // Hand email, phone and message links to the system
    else if ([@[@"mailto", @"tel", @"sms"] containsObject:scheme]) {
        [self openExternalURL:URL];
    }
    else if ([scheme isEqualToString:@"twitter"]) {
        NSDictionary *twitterSchemes = @{ @"Tweetbot": @"tweetbot:///user_profile/%@",
                                          @"Twitter": @"twitter://user?screen_name=%@" };
        [self presentSocialMediaAccountSheetWithHost:@"twitter.com"
                                          userHandle:URL.host
                                          appSchemes:twitterSchemes];
    }
    else if ([scheme isEqualToString:@"facebook"]) {
        NSDictionary *facebookScheme = @{ @"Facebook": @"fb://profile/%@" };
        [self presentSocialMediaAccountSheetWithHost:@"facebook.com"
                                          userHandle:URL.host
                                          appSchemes:facebookScheme];
    }
    else if ([scheme isEqualToString:@"instagram"]) {
        NSDictionary *instagramScheme = @{ @"Instagram": @"instagram://user?username=%@" };
        [self presentSocialMediaAccountSheetWithHost:@"instagram.com"
                                          userHandle:URL.host
                                          appSchemes:instagramScheme];
    }
}

- (void)presentWebViewControllerForURL:(NSURL *)URL
{
    SFSafariViewController *safariController = [[SFSafariViewController alloc] initWithURL:URL];
    safariController.transitioningDelegate = self; // Don't push like a navigation controller
    [self presentViewController:safariController animated:YES completion:nil];
}

- (void)presentWebSiteSheetWithURL:(NSURL *)URL
{
    NSArray *actions = [self alertActionsForWebPageWithURL:URL];
    [self presentActionViewControllerWithTitle:URL.absoluteString actions:actions];
}

- (void)presentSocialMediaAccountSheetWithHost:(NSString *)host
                                    userHandle:(NSString *)handle
                                    appSchemes:(NSDictionary<NSString *, NSString *> *)schemes
{
    NSBundle *resourceBundle = [TOWebContentViewController resourceBundle];
    NSString *URLString = [NSString stringWithFormat:@"https://%@/%@", host, handle];

    NSMutableArray *actions = [NSMutableArray array];

    // For each scheme, generate a title "Open In Scheme" and then set the URL to open that app
    for (NSString *appName in schemes) {
        // Generate the app specific URL link
        NSString *actionURLString = [NSString stringWithFormat:schemes[appName], handle];
        NSURL *actionURL = [NSURL URLWithString:actionURLString];

        // Make sure we can open that URL
        if ([UIApplication.sharedApplication canOpenURL:actionURL] == NO) { continue; }

        // Generate the 'Open In' string
        NSString *openInTemplate = NSLocalizedStringFromTableInBundle(@"TOWebContentViewController.Share.OpenIn",
                                                                      @"TOWebContentViewControllerLocalizable",
                                                                      resourceBundle, @"");
        NSString *openInTitle = [NSString stringWithFormat:openInTemplate, appName];

        // Configure the action with both
        UIAlertAction *appLinkAction = [UIAlertAction actionWithTitle:openInTitle
                                                                style:UIAlertActionStyleDefault
                                                              handler:^(UIAlertAction *action) {
            [self openExternalURL:actionURL];
        }];
        [actions addObject:appLinkAction];
    }

    // Add the "Open Web Page" and "Copy Link" actions
    [actions addObjectsFromArray:[self alertActionsForWebPageWithURL:[NSURL URLWithString:URLString]]];

    // Present the action sheet
    [self presentActionViewControllerWithTitle:URLString actions:actions];
}

- (NSArray *)alertActionsForWebPageWithURL:(NSURL *)URL
{
    NSBundle *resourceBundle = [TOWebContentViewController resourceBundle];
    NSMutableArray *actions = [NSMutableArray array];

    // Show the 'Open in Web' button
    NSString *showPageTitle = NSLocalizedStringFromTableInBundle(@"TOWebContentViewController.Share.ShowWebPage",
                                                                 @"TOWebContentViewControllerLocalizable",
                                                                 resourceBundle, @"");
    UIAlertAction *openLinkAction = [UIAlertAction actionWithTitle:showPageTitle
                                                             style:UIAlertActionStyleDefault
                                                           handler:^(UIAlertAction *action) {
        [self presentWebViewControllerForURL:URL];
    }];
    [actions addObject:openLinkAction];

    // Show the copy link action
    NSString *copyLinkTitle = NSLocalizedStringFromTableInBundle(@"TOWebContentViewController.Share.CopyLink",
                                                                 @"TOWebContentViewControllerLocalizable",
                                                                 resourceBundle, @"");
    UIAlertAction *copyLinkAction = [UIAlertAction actionWithTitle:copyLinkTitle
                                                             style:UIAlertActionStyleDefault
                                                           handler:^(UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string = URL.absoluteString;
    }];
    [actions addObject:copyLinkAction];

    return actions;
}

- (void)presentActionViewControllerWithTitle:(NSString *)title actions:(NSArray<UIAlertAction *> *)actions
{
    NSBundle *resourceBundle = [TOWebContentViewController resourceBundle];

    CGPoint tapPoint = self.lastTappedPoint;
    CGRect tapRect = (CGRect){tapPoint, {1,1}};

    UIAlertController *alertController = [UIAlertController alertControllerWithTitle:title
                                                                             message:nil
                                                                      preferredStyle:UIAlertControllerStyleActionSheet];
    alertController.modalPresentationStyle = UIModalPresentationPopover;

    // Add each action to the sheet
    for (UIAlertAction *action in actions) {
        [alertController addAction:action];
    }

    // Add a cancel button for all cases
    title = NSLocalizedStringFromTableInBundle(@"TOWebContentViewController.Share.Cancel",
                                               @"TOWebContentViewControllerLocalizable",
                                               resourceBundle, @"");
    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:title
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];
    [alertController addAction:cancelAction];

    UIPopoverPresentationController *popoverController = alertController.popoverPresentationController;
    popoverController.sourceRect = tapRect;
    popoverController.sourceView = self.view;
    popoverController.permittedArrowDirections = UIPopoverArrowDirectionDown;
    [self presentViewController:alertController animated:YES completion:nil];
}

#pragma mark - Gesture Recognizer -
- (void)tapRecognized:(UIGestureRecognizer *)recognizer
{
    self.lastTappedPoint = [recognizer locationInView:self.view];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
    return YES;
}

#pragma mark - Accessors -
- (WKWebView *)webView
{
    if (_webView) { return _webView; }

    // Create the web view on demand, so it can be configured before the view has loaded
    _webView = [[WKWebView alloc] initWithFrame:CGRectZero];
    _webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _webView.navigationDelegate = self;
    _webView.opaque = NO;
    _webView.backgroundColor = [UIColor clearColor];

    UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                    action:@selector(tapRecognized:)];
    tapRecognizer.delegate = self;
    [_webView.scrollView addGestureRecognizer:tapRecognizer];

    // Add the observer for the title if it was enabled before the web view was created
    if (_setsTitleFromContent) { [self addTitleObserver]; }

    return _webView;
}

- (void)setDefaultBackgroundColor:(UIColor *)defaultBackgroundColor
{
    if (defaultBackgroundColor == _defaultBackgroundColor) { return; }
    _defaultBackgroundColor = defaultBackgroundColor;

    if (self.viewLoaded) {
        UIColor *backgroundColor = _defaultBackgroundColor ?: [UIColor whiteColor];
        self.view.backgroundColor = backgroundColor;
        self.loadingBackgroundView.backgroundColor = backgroundColor;
        [self updateActivityIndicatorForBackgroundColor];
    }
}

- (void)setSetsTitleFromContent:(BOOL)setsTitleFromContent
{
    if (setsTitleFromContent == _setsTitleFromContent) { return; }

    // If it was already enabled, remove it before we change the value
    if (_setsTitleFromContent) { [self removeTitleObserver]; }

    _setsTitleFromContent = setsTitleFromContent;

    // If the new value is to add it, do so
    if (_setsTitleFromContent) { [self addTitleObserver]; }
}

+ (NSBundle *)resourceBundle
{
#if SWIFT_PACKAGE
    return SWIFTPM_MODULE_BUNDLE;
#else
    // When the source is compiled directly into an app or framework, the localizations live alongside this class.
    return [NSBundle bundleForClass:[TOWebContentViewController class]];
#endif
}

@end

