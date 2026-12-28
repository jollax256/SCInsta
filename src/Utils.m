#import "Utils.h"

@implementation SCIUtils

+ (BOOL)getBoolPref:(NSString *)key {
    if (![key length] || [[NSUserDefaults standardUserDefaults] objectForKey:key] == nil) return false;

    return [[NSUserDefaults standardUserDefaults] boolForKey:key];
}
+ (double)getDoublePref:(NSString *)key {
    if (![key length] || [[NSUserDefaults standardUserDefaults] objectForKey:key] == nil) return 0;

    return [[NSUserDefaults standardUserDefaults] doubleForKey:key];
}
+ (NSString *)getStringPref:(NSString *)key {
    if (![key length] || [[NSUserDefaults standardUserDefaults] objectForKey:key] == nil) return @"";

    return [[NSUserDefaults standardUserDefaults] stringForKey:key];
}

+ (_Bool)liquidGlassEnabledBool:(_Bool)fallback {
    BOOL setting = [SCIUtils getBoolPref:@"liquid_glass_surfaces"];
    return setting ? true : fallback;
}

+ (void)cleanCache {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray<NSError *> *deletionErrors = [NSMutableArray array];

    // Temp folder
    // * disabled bc app crashed trying to delete certain files inside it
    // todo: remove the above disclaimer if this new code doesn't cause crashing
    NSArray *tempFolderContents = [fileManager contentsOfDirectoryAtURL:[NSURL fileURLWithPath:NSTemporaryDirectory()] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];

    for (NSURL *fileURL in tempFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError) [deletionErrors addObject:cacheItemDeletionError];
    }

    // Analytics folder
    NSString *analyticsFolder = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Application Support/com.burbn.instagram/analytics"];
    NSArray *analyticsFolderContents = [fileManager contentsOfDirectoryAtURL:[[NSURL alloc] initFileURLWithPath:analyticsFolder] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];

    for (NSURL *fileURL in analyticsFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError) [deletionErrors addObject:cacheItemDeletionError];
    }
    
    // Caches folder
    NSString *cachesFolder = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES) objectAtIndex:0] stringByAppendingPathComponent:@"Caches"];
    NSArray *cachesFolderContents = [fileManager contentsOfDirectoryAtURL:[[NSURL alloc] initFileURLWithPath:cachesFolder] includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:nil];
    
    for (NSURL *fileURL in cachesFolderContents) {
        NSError *cacheItemDeletionError;
        [fileManager removeItemAtURL:fileURL error:&cacheItemDeletionError];

        if (cacheItemDeletionError) [deletionErrors addObject:cacheItemDeletionError];
    }

    // Log errors
    if (deletionErrors.count > 1) {

        for (NSError *error in deletionErrors) {
            NSLog(@"[SCInsta] File Deletion Error: %@", error);
        }

    }

}

// Displaying View Controllers
+ (void)showQuickLookVC:(NSArray<id> *)items {
    QLPreviewController *previewController = [[QLPreviewController alloc] init];
    QuickLookDelegate *quickLookDelegate = [[QuickLookDelegate alloc] initWithPreviewItemURLs:items];

    previewController.dataSource = quickLookDelegate;
    
    [topMostController() presentViewController:previewController animated:true completion:nil];
}
+ (void)showShareVC:(id)item {
    UIActivityViewController *acVC = [[UIActivityViewController alloc] initWithActivityItems:@[item] applicationActivities:nil];
    if (is_iPad()) {
        acVC.popoverPresentationController.sourceView = topMostController().view;
        acVC.popoverPresentationController.sourceRect = CGRectMake(topMostController().view.bounds.size.width / 2.0, topMostController().view.bounds.size.height / 2.0, 1.0, 1.0);
    }
    [topMostController() presentViewController:acVC animated:true completion:nil];
}
+ (void)showSettingsVC:(UIWindow *)window {
    UIViewController *rootController = [window rootViewController];
    SCISettingsViewController *settingsViewController = [SCISettingsViewController new];
    UINavigationController *navigationController = [[UINavigationController alloc] initWithRootViewController:settingsViewController];
    
    [rootController presentViewController:navigationController animated:YES completion:nil];
}

// Colours
+ (UIColor *)SCIColor_Primary {
    return [UIColor colorWithRed:0/255.0 green:152/255.0 blue:254/255.0 alpha:1];
};

// Errors
+ (NSError *)errorWithDescription:(NSString *)errorDesc {
    return [self errorWithDescription:errorDesc code:1];
}
+ (NSError *)errorWithDescription:(NSString *)errorDesc code:(NSInteger)errorCode {
    NSError *error = [ NSError errorWithDomain:@"com.socuul.scinsta" code:errorCode userInfo:@{ NSLocalizedDescriptionKey: errorDesc } ];
    return error;
}

+ (JGProgressHUD *)showErrorHUDWithDescription:(NSString *)errorDesc {
    return [self showErrorHUDWithDescription:errorDesc dismissAfterDelay:4.0];
}
+ (JGProgressHUD *)showErrorHUDWithDescription:(NSString *)errorDesc dismissAfterDelay:(CGFloat)dismissDelay {
    JGProgressHUD *hud = [[JGProgressHUD alloc] init];
    hud.textLabel.text = errorDesc;
    hud.indicatorView = [[JGProgressHUDErrorIndicatorView alloc] init];
    hud.interactionType = JGProgressHUDInteractionTypeBlockNoTouches;

    [hud showInView:topMostController().view];
    [hud dismissAfterDelay:dismissDelay];

    return hud;
}

// Media
+ (NSURL *)getPhotoUrl:(IGPhoto *)photo {
    if (!photo) return nil;

    // Get highest quality photo link
    NSURL *photoUrl = [photo imageURLForWidth:100000.00];

    return photoUrl;
}
+ (NSURL *)getPhotoUrlForMedia:(IGMedia *)media {
    if (!media) return nil;

    IGPhoto *photo = media.photo;

    return [SCIUtils getPhotoUrl:photo];
}
// Picks the largest entry from a list of video versions (dictionaries or model objects)
static NSURL *sciBestURLFromVideoVersions(id versions) {
    if ([versions isKindOfClass:[NSSet class]]) versions = [(NSSet *)versions allObjects];
    if (![versions isKindOfClass:[NSArray class]]) return nil;

    NSURL *bestUrl = nil;
    double bestArea = -1;
    for (id version in (NSArray *)versions) {
        @try {
            // Dictionaries use "url", model objects (IGAPIVideoVersion) use urlString
            NSString *urlKey = ![version isKindOfClass:[NSDictionary class]] && [version respondsToSelector:@selector(urlString)]
                             ? @"urlString" : @"url";
            // Note: valueForKey: throws on objects missing the key, skipping that entry
            id rawUrl = [version valueForKey:urlKey];
            NSURL *url = [rawUrl isKindOfClass:[NSURL class]] ? rawUrl
                       : ([rawUrl isKindOfClass:[NSString class]] && [rawUrl length] ? [NSURL URLWithString:rawUrl] : nil);
            if (!url) continue;

            id width = [version valueForKey:@"width"];
            id height = [version valueForKey:@"height"];
            double area = ([width respondsToSelector:@selector(doubleValue)] ? [width doubleValue] : 0)
                        * ([height respondsToSelector:@selector(doubleValue)] ? [height doubleValue] : 0);
            if (area > bestArea) { bestArea = area; bestUrl = url; }
        } @catch (NSException *e) { /* continue */ }
    }
    return bestUrl;
}

+ (NSURL *)getVideoUrl:(IGVideo *)video {
    if (!video) return nil;

    // ── 0. Best method: _videoVersionDictionaries (used by BHInstagram) ──
    // Direct ivar access to the structured video versions array.
    // Each entry is an NSDictionary with keys: url, width, height, type, id.
    // Pick the highest resolution (largest area).
    @try {
        NSArray *versions = [video valueForKey:@"_videoVersionDictionaries"];
        if ([versions isKindOfClass:[NSArray class]] && versions.count > 0) {
            NSDictionary *best = nil;
            NSInteger bestArea = 0;
            for (NSDictionary *v in versions) {
                if (![v isKindOfClass:[NSDictionary class]]) continue;
                NSInteger w = [v[@"width"] integerValue];
                NSInteger h = [v[@"height"] integerValue];
                NSInteger area = w * h;
                if (area > bestArea) { bestArea = area; best = v; }
            }
            if (!best) best = versions.firstObject;
            NSString *urlString = best[@"url"];
            if (urlString.length) {
                NSURL *url = [NSURL URLWithString:urlString];
                if (url) {
                    NSLog(@"[SCInsta] getVideoUrl: found via _videoVersionDictionaries (%ldx%ld)",
                          (long)[best[@"width"] integerValue], (long)[best[@"height"] integerValue]);
                    return url;
                }
            }
        }
    } @catch (NSException *e) {
        NSLog(@"[SCInsta] getVideoUrl _videoVersionDictionaries exception: %@", e);
    }

    // ── 0b. Other names for the versions list in newer IG versions ──
    for (NSString *key in @[@"videoVersions", @"videoVersionDictionaries"]) {
        @try {
            // Note: valueForKey: checks both the getter and the ivar (with or without underscore)
            NSURL *url = sciBestURLFromVideoVersions([video valueForKey:key]);
            if (url) return url;
        } @catch (NSException *e) { /* continue */ }
    }

    @try {
        // 1. Legacy API: returns array of dicts sorted by size ascending
        if ([video respondsToSelector:@selector(sortedVideoURLsBySize)]) {
            NSArray<NSDictionary *> *sorted = [video sortedVideoURLsBySize];
            NSDictionary *best = sorted.lastObject;
            NSString *urlString = best[@"url"];
            if (urlString.length) return [NSURL URLWithString:urlString];
        }
    } @catch (NSException *e) {
        NSLog(@"[SCInsta] getVideoUrl sortedVideoURLsBySize exception: %@", e);
    }

    @try {
        // 2. Modern API: returns an NSSet of NSURL objects — pick longest (highest quality)
        if ([video respondsToSelector:@selector(allVideoURLs)]) {
            NSSet *urls = [video allVideoURLs];
            NSURL *best = nil;
            NSUInteger bestLen = 0;
            for (id u in urls) {
                NSURL *asURL = [u isKindOfClass:[NSURL class]] ? u
                             : ([u isKindOfClass:[NSString class]] ? [NSURL URLWithString:u] : nil);
                if (!asURL) continue;
                NSUInteger len = asURL.absoluteString.length;
                if (len > bestLen) { bestLen = len; best = asURL; }
            }
            if (best) return best;
        }
    } @catch (NSException *e) {
        NSLog(@"[SCInsta] getVideoUrl allVideoURLs exception: %@", e);
    }

    // 3. Try additional single-URL selectors used in newer IG versions
    NSArray<NSString *> *singleURLSelectors = @[
        @"videoURL", @"bestVideoURL", @"downloadURL",
        @"dashVideoURL", @"url", @"mediaURL"
    ];
    for (NSString *selName in singleURLSelectors) {
        @try {
            SEL sel = NSSelectorFromString(selName);
            if (![video respondsToSelector:sel]) continue;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id result = [video performSelector:sel];
#pragma clang diagnostic pop
            if ([result isKindOfClass:[NSURL class]] && ((NSURL *)result).absoluteString.length > 0) {
                return result;
            }
            if ([result isKindOfClass:[NSString class]] && ((NSString *)result).length > 0) {
                NSURL *u = [NSURL URLWithString:result];
                if (u) return u;
            }
        } @catch (NSException *e) { /* continue */ }
    }

    return nil;
}
+ (NSURL *)getVideoUrlForMedia:(IGMedia *)media {
    if (!media) return nil;

    @try {
        if ([media respondsToSelector:@selector(video)]) {
            NSURL *url = [SCIUtils getVideoUrl:media.video];
            if (url) return url;
        }
    } @catch (NSException *e) {
        NSLog(@"[SCInsta] getVideoUrlForMedia exception: %@", e);
    }

    // Fallback: raw API response fields stored on the media object
    @try {
        id fieldCache = [SCIUtils getIvarForObj:media name:"_fieldCache"];
        if ([fieldCache isKindOfClass:[NSDictionary class]]) {
            return sciBestURLFromVideoVersions(fieldCache[@"video_versions"]);
        }
    } @catch (NSException *e) {
        NSLog(@"[SCInsta] getVideoUrlForMedia field cache exception: %@", e);
    }
    return nil;
}

// View Controllers
+ (UIViewController *)viewControllerForView:(UIView *)view {
    NSString *viewDelegate = @"viewDelegate";
    if ([view respondsToSelector:NSSelectorFromString(viewDelegate)]) {
        return [view valueForKey:viewDelegate];
    }

    return nil;
}

+ (UIViewController *)viewControllerForAncestralView:(UIView *)view {
    NSString *_viewControllerForAncestor = @"_viewControllerForAncestor";
    if ([view respondsToSelector:NSSelectorFromString(_viewControllerForAncestor)]) {
        return [view valueForKey:_viewControllerForAncestor];
    }

    return nil;
}

+ (UIViewController *)nearestViewControllerForView:(UIView *)view {
    return [self viewControllerForView:view] ?: [self viewControllerForAncestralView:view];
}

// Functions
+ (NSString *)IGVersionString {
    return [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleShortVersionString"];
};
+ (BOOL)isNotch {
    return [[[UIApplication sharedApplication] keyWindow] safeAreaInsets].bottom > 0;
};

+ (BOOL)existingLongPressGestureRecognizerForView:(UIView *)view {
    NSArray *allRecognizers = view.gestureRecognizers;

    for (UIGestureRecognizer *recognizer in allRecognizers) {
        if ([[recognizer class] isSubclassOfClass:[UILongPressGestureRecognizer class]]) {
            return YES;
        }
    }

    return NO;
}

// Alerts
+ (BOOL)showConfirmation:(void(^)(void))okHandler title:(NSString *)title {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title message:@"Are you sure?" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Yes" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        okHandler();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"No!" style:UIAlertActionStyleCancel handler:nil]];

    [topMostController() presentViewController:alert animated:YES completion:nil];

    return nil;
};
+ (BOOL)showConfirmation:(void(^)(void))okHandler cancelHandler:(void(^)(void))cancelHandler title:(NSString *)title {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:title message:@"Are you sure?" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Yes" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        okHandler();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"No!" style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        if (cancelHandler != nil) {
            cancelHandler();
        }
    }]];

    [topMostController() presentViewController:alert animated:YES completion:nil];

    return nil;
};
+ (BOOL)showConfirmation:(void(^)(void))okHandler {
    return [self showConfirmation:okHandler title:nil];
};
+ (BOOL)showConfirmation:(void(^)(void))okHandler cancelHandler:(void(^)(void))cancelHandler {
    return [self showConfirmation:okHandler cancelHandler:cancelHandler title:nil];
}
+ (void)showRestartConfirmation {
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Restart required" message:@"You must restart the app to apply this change" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Restart" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        exit(0);
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];

    [topMostController() presentViewController:alert animated:YES completion:nil];
};

// Toasts
+ (void)showToastForDuration:(double)duration title:(NSString *)title {
    [SCIUtils showToastForDuration:duration title:title subtitle:nil];
}
+ (void)showToastForDuration:(double)duration title:(NSString *)title subtitle:(NSString *)subtitle {
    // Root VC
    Class rootVCClass = NSClassFromString(@"IGRootViewController");

    UIViewController *topMostVC = topMostController();
    if (![topMostVC isKindOfClass:rootVCClass]) return;

    IGRootViewController *rootVC = (IGRootViewController *)topMostVC;

    // Presenter
    IGActionableConfirmationToastPresenter *toastPresenter = [rootVC toastPresenter];
    if (toastPresenter == nil) return;

    // View Model
    Class modelClass = NSClassFromString(@"IGActionableConfirmationToastViewModel");
    IGActionableConfirmationToastViewModel *model = [modelClass new];
    
    [model setValue:title forKey:@"text_annotatedTitleText"];
    [model setValue:subtitle forKey:@"text_annotatedSubtitleText"];

    // Show new toast, after clearing existing one
    [toastPresenter hideAlert];
    [toastPresenter showAlertWithViewModel:model isAnimated:true animationDuration:duration presentationPriority:0 tapActionBlock:nil presentedHandler:nil dismissedHandler:nil];
}

// Math
+ (NSUInteger)decimalPlacesInDouble:(double)value {
    NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
    [formatter setNumberStyle:NSNumberFormatterDecimalStyle];
    [formatter setMaximumFractionDigits:15]; // Allow enough digits for double precision
    [formatter setMinimumFractionDigits:0];
    [formatter setDecimalSeparator:@"."]; // Force dot for internal logic, then respect locale for final display if needed

    NSString *stringValue = [formatter stringFromNumber:@(value)];

    // Find decimal separator
    NSRange decimalRange = [stringValue rangeOfString:formatter.decimalSeparator];

    if (decimalRange.location == NSNotFound) {
        return 0;
    } else {
        return stringValue.length - (decimalRange.location + decimalRange.length);
    }
}

// Ivars
+ (id)getIvarForObj:(id)obj name:(const char *)name {
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), name);
    if (!ivar) return nil;

    return object_getIvar(obj, ivar);
}
+ (void)setIvarForObj:(id)obj name:(const char *)name value:(id)value {
    Ivar ivar = class_getInstanceVariable(object_getClass(obj), name);
    if (!ivar) return;
    
    object_setIvarWithStrongDefault(obj, ivar, value);
}


@end