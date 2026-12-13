// Objective-C host for test_ios_ime_unicode.py. UIKit positions are UTF-16
// offsets. SDL editing positions count Unicode code points.
#import <Foundation/Foundation.h>
#include <SDL3/SDL_events.h>
#include <SDL3/SDL_keyboard.h>
#include <cstdio>
#include <string>
#include <vector>

static std::vector<std::string> events;
static int failures;
static bool hardwareKeyboard;

static void expect(const char* name, std::vector<std::string> expected) {
	const bool ok = events == expected;
	std::printf("%s %s\n", ok ? "PASS" : "FAIL", name);
	if (!ok) {
		++failures;
		for (const auto& event : expected) std::printf("  expected [%s]\n", event.c_str());
		for (const auto& event : events) std::printf("  received [%s]\n", event.c_str());
	}
	events.clear();
}

static NSString* checkedUTF8(const char* text) {
	NSString* value = text ? [NSString stringWithUTF8String:text] : nil;
	if (!value) events.emplace_back(text ? "invalid UTF-8" : "NULL UTF-8");
	return value ?: @"";
}

size_t SDLCALL SDL_utf8strlen(const char* text) {
	return [checkedUTF8(text) lengthOfBytesUsingEncoding:NSUTF32LittleEndianStringEncoding] / 4;
}

// Decode one scalar with Foundation in place of linking the SDL library.
Uint32 SDLCALL SDL_StepUTF8(const char** text, size_t*) {
	NSString* remaining = checkedUTF8(*text);
	if (remaining.length == 0) return 0;
	unichar first = [remaining characterAtIndex:0];
	bool pair = CFStringIsSurrogateHighCharacter(first);
	*text += [[remaining substringToIndex:pair ? 2 : 1] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
	return pair ? CFStringGetLongCharacterForSurrogatePair(first, [remaining characterAtIndex:1]) : first;
}

#define BX_PLATFORM_IOS 1
#define BX_PLATFORM_ANDROID 0
namespace CodeCvt {
int utf8_count_characters(const char* text) { return static_cast<int>(SDL_utf8strlen(text)); }
}
static struct { bool isVirtualGamepadEnabled() { return false; } } SharedController;

static void testDoraEditing() {
	SDL_Event event{};
	event.type = SDL_EVENT_TEXT_EDITING;
	event.edit.text = "中😀ab";
	event.edit.start = 2;
	event.edit.length = 1;
	bool suppressKeyboardEvent = false;
	switch (event.type) {
#include "DoraTextEditing.inc"
	}
	if (suppressKeyboardEvent || event.edit.start != 2 || event.edit.length != 1) {
		events.emplace_back("selection changed or event suppressed");
	}
	expect("Dora preserves a selection inside the marked text", {});
}

// Record the events consumed by Dora's text editor. Printable key presses
// are separate from SDL_EVENT_TEXT_INPUT and do not insert any text.
#define SDL_GLOBAL_KEYBOARD_ID 0
bool SDLCALL SDL_HasKeyboard() { return hardwareKeyboard; }
static bool SDL_HardwareKeyboardKeyPressed() { return hardwareKeyboard; }
static void SDL_SendKeyboardUnicodeKey(Uint64, Uint32 point) {
	if (point >= 0xd800 && point <= 0xdfff) events.emplace_back("surrogate key");
}
static void SDL_SendScreenKeyboardShown() { }
static void SDL_SendScreenKeyboardHidden() { }
static bool SDL_SendKeyboardKey(Uint64, SDL_KeyboardID, int, SDL_Scancode scan, bool down) {
	if (scan != SDL_SCANCODE_BACKSPACE) events.emplace_back("unexpected key");
	events.emplace_back(down ? "down" : "up");
	return true;
}
static void SDL_SendEditingText(const char* text, int start, int length) {
	events.push_back("edit(" + std::to_string(start) + "," + std::to_string(length)
		+ ") " + checkedUTF8(text).UTF8String);
}
static void SDL_SendKeyboardText(const char* text) {
	events.push_back(std::string("input ") + checkedUTF8(text).UTF8String);
}

@interface UITextPosition : NSObject
@property(nonatomic) NSInteger offset;
@end
@implementation UITextPosition
@end

@interface UITextRange : NSObject
@property(nonatomic, strong) UITextPosition *start, *end;
@end
@implementation UITextRange
@end

static NSString* const UITextContentTypePassword = @"password";
@interface UITextField : NSObject
@property(nonatomic, copy) NSString* text;
@property(nonatomic, copy) NSString* textContentType;
@property(nonatomic) BOOL secureTextEntry;
@property(nonatomic, strong) UITextRange *markedTextRange, *selectedTextRange;
@end
@implementation UITextField
- (id)window { return self; }
- (BOOL)becomeFirstResponder { return YES; }
- (BOOL)resignFirstResponder { return YES; }
- (NSInteger)offsetFromPosition:(UITextPosition*)from toPosition:(UITextPosition*)to {
	return to.offset - from.offset;
}
- (UITextRange*)textRangeFromPosition:(UITextPosition*)from toPosition:(UITextPosition*)to {
	UITextRange* range = [UITextRange new];
	range.start = from;
	range.end = to;
	return range;
}
- (NSString*)textInRange:(UITextRange*)range {
	return [self.text substringWithRange:NSMakeRange(range.start.offset, range.end.offset - range.start.offset)];
}
@end

@interface InputController : NSObject {
@public
	UITextField* textField;
	NSString *committedText, *obligateForBackspace;
	BOOL isOTPMode, textFieldFocused, composing;
}
@end
@implementation InputController
#include "UIKitTextInput.inc"
@end

static UITextRange* rangeAt(UITextField* field, NSInteger offset, NSInteger length) {
	UITextPosition *start = [UITextPosition new], *end = [UITextPosition new];
	start.offset = offset;
	end.offset = offset + length;
	return [field textRangeFromPosition:start toPosition:end];
}

static InputController* start(bool otp = false) {
	InputController* controller = [InputController new];
	controller->textField = [UITextField new];
	controller->obligateForBackspace = [@"" stringByPaddingToLength:64 withString:@" " startingAtIndex:0];
	[controller resetTextState];
	controller->isOTPMode = otp;
	[controller startTextInput];
	return controller;
}

static void change(InputController* controller, NSString* value, NSString* marked = nil, NSInteger caret = 0, NSInteger length = 0) {
	UITextField* field = controller->textField;
	NSString* prefix = controller->isOTPMode ? @"" : controller->obligateForBackspace;
	field.text = [prefix stringByAppendingString:value];
	field.markedTextRange = marked ? rangeAt(field, field.text.length, marked.length) : nil;
	field.selectedTextRange = rangeAt(field, field.text.length + caret, length);
	if (marked) field.text = [field.text stringByAppendingString:marked];
	[controller textFieldTextDidChange:[NSNotification notificationWithName:@"textChanged" object:field]];
}

int main() {
	@autoreleasepool {
		testDoraEditing();
		InputController* controller = start();
		change(controller, @"", @"n", 1);
		change(controller, @"", @"ni", 2);
		expect("pinyin is preedit only", {"edit(1,0) n", "edit(2,0) ni"});
		change(controller, @"你");
		expect("end preedit before commit", {"edit(0,0) ", "input 你"});
		change(controller, @"你");
		expect("duplicate commit notification", {});
		change(controller, @"你", @"中😀a", 3);
		expect("UTF-32 caret within a noninitial marked range", {"edit(2,0) 中😀a"});
		change(controller, @"你", @"中😀a", 1, 2);
		expect("UTF-32 selection length for a surrogate pair", {"edit(1,1) 中😀a"});
		change(controller, @"你", @"中😀a", 2);
		expect("a split surrogate cursor moves back to its scalar boundary", {"edit(1,0) 中😀a"});
		change(controller, @"你", @"中😀a", -1, 7);
		expect("a selection extending past the marked range is clamped", {"edit(0,3) 中😀a"});
		change(controller, @"你", @"e\u0301b", 2);
		expect("combining mark is a separate code point", {"edit(2,0) e\u0301b"});
		change(controller, @"你");
		change(controller, @"你");
		expect("cancel clears preedit only once", {"edit(0,0) "});
		change(controller, @"你好啊");
		change(controller, @"你");
		expect("two Chinese backspaces have separate key pairs", {"input 好啊", "down", "up", "down", "up"});
		change(controller, @"你😀");
		change(controller, @"你😁");
		expect("same high surrogate emoji replacement", {"input 😀", "down", "up", "input 😁"});
		change(controller, @"你😁𠀀");
		change(controller, @"你😁𠀁");
		expect("same high surrogate Han replacement", {"input 𠀀", "down", "up", "input 𠀁"});
		change(controller, @"你😁𠀁", @"hao", 3);
		expect("preedit before focus transfer", {"edit(3,0) hao"});
		[controller stopTextInput];
		[controller startTextInput];
		change(controller, @"新");
		expect("new editor inherits no pending composition or backspaces", {"input 新"});
		hardwareKeyboard = true;
		change(controller, @"");
		expect("hardware deletion does not synthesize a second backspace", {});
		hardwareKeyboard = false;
		InputController* secure = start();
		secure->textField.secureTextEntry = YES;
		change(secure, @"", @"mi", 2);
		change(secure, @"密");
		expect("secure preedit stays private and the commit arrives once", {"input 密"});
		secure->textField.secureTextEntry = NO;
		secure->textField.textContentType = UITextContentTypePassword;
		change(secure, @"密", @"ma", 2);
		expect("password field preedit stays private", {});
		InputController* otp = start(true);
		change(otp, @"", @"1", 1);
		change(otp, @"1");
		expect("OTP never exposes marked input", {"input 1"});
		change(otp, @"123456");
		expect("OTP rejects bulk insertion", {});
	}
	return failures ? 1 : 0;
}
