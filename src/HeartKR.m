// HeartKR.dylib — companion tweak for the Korean "Heart" build.
// Goals:
//   1) Suppress the forced "update required" popups.
//   2) Add a "theme" button to the Settings screen (no table-row surgery → no crash).
//   3) Neutralize the self-termination tamper checks at runtime (no byte patching).
// All hooks are runtime method swaps; the main executable's code bytes are never
// modified, so no code-hash / release-fingerprint self-check is disturbed.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

// Set to 0 to leave the app's tamper/anti-injection checks untouched.
#ifndef KR_TAMPER_BYPASS
#define KR_TAMPER_BYPASS 1
#endif

#pragma mark - stub implementations

static BOOL kr_retNO(__unused id self, __unused SEL _cmd) { return NO; }
static void kr_void0(__unused id self, __unused SEL _cmd) { }
static void kr_void1(__unused id self, __unused SEL _cmd, __unused id a) { }

// Replace a class (+) method's implementation in place.
static void kr_swapClassMethod(const char *clsName, const char *selName, IMP imp) {
    Class c = objc_getClass(clsName);
    if (!c) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getClassMethod(c, sel);
    if (!m) return;
    method_setImplementation(m, imp);
}

#pragma mark - Settings theme button

static IMP kr_origSettingsViewDidLoad = NULL;

static void kr_openThemes(void) {
    Class mgrCls = objc_getClass("HeartThemeManager");
    if (!mgrCls) return;
    id mgr = ((id (*)(id, SEL))objc_msgSend)((id)mgrCls, sel_registerName("shared"));
    if (!mgr) return;
    SEL show = sel_registerName("showThemes");
    if (![mgr respondsToSelector:show]) return;
    ((void (*)(id, SEL))objc_msgSend)(mgr, show);
}

static void kr_settingsViewDidLoad(id self, SEL _cmd) {
    if (kr_origSettingsViewDidLoad) {
        ((void (*)(id, SEL))kr_origSettingsViewDidLoad)(self, _cmd);
    }
    @try {
        UIViewController *vc = (UIViewController *)self;
        UINavigationItem *ni = vc.navigationItem;
        if (!ni) return;

        UIBarButtonItem *item =
            [[UIBarButtonItem alloc] initWithTitle:@"🎨 테마"
                                             style:UIBarButtonItemStylePlain
                                            target:nil
                                            action:NULL];
        // Use a block action so we don't depend on a target selector existing.
        if (@available(iOS 14.0, *)) {
            item.primaryAction = [UIAction actionWithTitle:@"🎨 테마"
                                                     image:nil
                                                identifier:nil
                                                   handler:^(__unused UIAction *a) {
                                                       kr_openThemes();
                                                   }];
        }

        NSMutableArray *items = [NSMutableArray array];
        if (ni.rightBarButtonItems) [items addObjectsFromArray:ni.rightBarButtonItems];
        // avoid adding twice
        for (UIBarButtonItem *b in items) {
            if ([b.title isEqualToString:@"🎨 테마"]) return;
        }
        [items insertObject:item atIndex:0];
        ni.rightBarButtonItems = items;
    } @catch (__unused NSException *e) {
    }
}

static void kr_hookSettings(void) {
    Class c = objc_getClass("AISSettingsViewController");
    if (!c) return;
    Method m = class_getInstanceMethod(c, @selector(viewDidLoad));
    if (!m) return;
    kr_origSettingsViewDidLoad = method_getImplementation(m);
    method_setImplementation(m, (IMP)kr_settingsViewDidLoad);
}

#pragma mark - init

__attribute__((constructor))
static void kr_init(void) {
    @autoreleasepool {
        // 1) Kill the forced-update prompts.
        kr_swapClassMethod("AISAnnouncementCoordinator", "isForceUpdateRequired",             (IMP)kr_retNO);
        kr_swapClassMethod("AISAnnouncementCoordinator", "presentCachedForceUpdateIfNeededFrom:",   (IMP)kr_void1);
        kr_swapClassMethod("AISAnnouncementCoordinator", "presentUpdateRequiredBeforeFeedbackFrom:", (IMP)kr_void1);

#if KR_TAMPER_BYPASS
        // 2) Stop the self-termination tamper checks (runtime only).
        kr_swapClassMethod("AISAntiHook",       "enforceNoInjectionOrAbort",          (IMP)kr_void0);
        kr_swapClassMethod("AISDeviceUDIDStore","enforceIntegrityOnColdLaunchOrAbort", (IMP)kr_void0);
#endif

        // 3) Add the theme entry to Settings.
        kr_hookSettings();
    }
}
