// Objective-C host for test_ios_scene_documents.py. No UIKit runtime required.
#import <Foundation/Foundation.h>
#include <cassert>
#include <cstdio>
#include <string>
#include <vector>

static std::vector<std::string> delivered, forwarded;
namespace Dora {
struct Application {
	static void queueReceivedFile(std::string path) { delivered.push_back(path); }
};
}

@protocol UIDocumentPickerDelegate
@end
@class UIDocumentPickerViewController, UIApplication, UIScene, UISceneSession;
typedef NSString* UIApplicationOpenURLOptionsKey;

@interface UIOpenURLContext : NSObject
@property(nonatomic, strong) NSURL* URL;
@end
@implementation UIOpenURLContext
@end

@interface UISceneConnectionOptions : NSObject
@property(nonatomic, strong) NSSet<UIOpenURLContext*>* URLContexts;
@end
@implementation UISceneConnectionOptions
@end

@interface UISceneConfiguration : NSObject
@property(nonatomic, assign) Class delegateClass;
@end
@implementation UISceneConfiguration
@end

@interface SDLUIKitDelegate : NSObject
+ (NSString*)getAppDelegateClassName;
- (BOOL)application:(UIApplication*)app openURL:(NSURL*)url options:(NSDictionary*)options;
@end
@implementation SDLUIKitDelegate
+ (NSString*)getAppDelegateClassName { return @"SDLUIKitDelegate"; }
- (BOOL)application:(UIApplication*)app openURL:(NSURL*)url options:(NSDictionary*)options {
	forwarded.push_back(url.absoluteString.UTF8String);
	return NO;
}
@end

@interface SDLUIKitSceneDelegate : NSObject
@property(nonatomic, strong) NSSet<UIOpenURLContext*>* launch;
+ (NSString*)getSceneDelegateClassName;
- (void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options;
- (void)scene:(UIScene*)scene openURLContexts:(NSSet<UIOpenURLContext*>*)contexts;
- (UISceneConfiguration*)application:(UIApplication*)app configurationForConnectingSceneSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options;
- (void)processLaunchURLs;
@end
@implementation SDLUIKitSceneDelegate
+ (NSString*)getSceneDelegateClassName { return @"SDLUIKitSceneDelegate"; }
- (void)handleURL:(NSURL*)url { forwarded.push_back(url.absoluteString.UTF8String); }
- (void)scene:(UIScene*)scene willConnectToSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options {
	self.launch = options.URLContexts;
}
- (void)processLaunchURLs {
	for (UIOpenURLContext* context in self.launch) [self handleURL:context.URL];
	self.launch = nil;
}
- (void)scene:(UIScene*)scene openURLContexts:(NSSet<UIOpenURLContext*>*)contexts {
	for (UIOpenURLContext* context in contexts) [self handleURL:context.URL];
}
- (UISceneConfiguration*)application:(UIApplication*)app configurationForConnectingSceneSession:(UISceneSession*)session options:(UISceneConnectionOptions*)options {
	auto config = [UISceneConfiguration new];
	config.delegateClass = [SDLUIKitSceneDelegate class];
	return config;
}
@end

// Synchronous access to a local fixture instead of a system file provider.
@interface LocalCoordinator : NSFileCoordinator
@end
@implementation LocalCoordinator
- (void)coordinateReadingItemAtURL:(NSURL*)url options:(NSFileCoordinatorReadingOptions)options error:(NSError**)error byAccessor:(void (NS_NOESCAPE ^)(NSURL*))action {
	action(url);
}
@end
#define NSFileCoordinator LocalCoordinator
#include "DoraDocumentHandlers.inc"
#undef NSFileCoordinator

static UIOpenURLContext* context(NSString* url) {
	auto obj = [UIOpenURLContext new];
	obj.URL = [url hasPrefix:@"/"] ? [NSURL fileURLWithPath:url] : [NSURL URLWithString:url];
	return obj;
}

static void waitFor(unsigned entries) {
	auto until = [NSDate dateWithTimeIntervalSinceNow:6.0];
	while (delivered.size() < entries && until.timeIntervalSinceNow > 0.0) {
		[[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
	}
	assert(delivered.size() == entries);
}

int main() {
	@autoreleasepool {
		assert([NSTemporaryDirectory() containsString:@"ios-scene-docs-"]);
		auto source = [NSTemporaryDirectory() stringByAppendingPathComponent:@"中文游戏.zip"];
		auto data = [NSData dataWithContentsOfFile:source];
		assert(data.length);
		Class selected = NSClassFromString([SDLUIKitSceneDelegate getSceneDelegateClassName]);
		assert(selected != [SDLUIKitSceneDelegate class]);
		auto app = (SDLUIKitSceneDelegate*)[selected new];
		auto cfg = [app application:nil configurationForConnectingSceneSession:nil options:nil];
		assert(cfg.delegateClass == selected);
		auto scene = (SDLUIKitSceneDelegate*)[cfg.delegateClass new];
		auto opts = [UISceneConnectionOptions new];
		opts.URLContexts = [NSSet setWithArray:@[context(source), context(@"dora-ssr://open?project=hello")]];
		[scene scene:nil willConnectToSession:nil options:opts];
		assert(forwarded.empty());
		waitFor(1);
		[scene processLaunchURLs];
		assert(delivered.size() == 1 && forwarded.size() == 1 && forwarded[0] == "dora-ssr://open?project=hello");
		auto copied = [NSString stringWithUTF8String:delivered[0].c_str()];
		assert([copied containsString:@"game-inbox/"] && ![copied isEqual:source]);
		assert([data isEqual:[NSData dataWithContentsOfFile:copied]]);
		puts("PASS cold launch copies ZIP before deferred SDL dispatch and forwards the project URL");

		[scene scene:nil openURLContexts:[NSSet setWithArray:@[context(source), context(@"https://example.invalid/hi")]]];
		waitFor(2);
		assert(delivered[0] != delivered[1] && forwarded.size() == 2 && forwarded[1] == "https://example.invalid/hi");
		puts("PASS warm launch makes a unique copy and forwards only the non-file URL");

		auto fallback = (SDLUIKitDelegate*)[NSClassFromString([SDLUIKitDelegate getAppDelegateClassName]) new];
		assert([fallback application:nil openURL:context(source).URL options:@{}]);
		waitFor(3);
		assert(![fallback application:nil openURL:context(@"https://example.invalid/hi").URL options:@{}]);
		assert(forwarded.size() == 3);
		puts("PASS legacy delegate copies files and forwards non-file URLs");
	}
}
