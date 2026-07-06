#include <nanogui/nanogui.h>
#import <Cocoa/Cocoa.h>

NAMESPACE_BEGIN(nanogui)

/* Run an AppleScript snippet via /usr/bin/osascript and return its trimmed
   stdout, or "" if the user cancelled (non-zero exit) or the tool failed. */
static std::string run_osascript(NSString *script) {
    NSTask *task = [[NSTask alloc] init];
    [task setLaunchPath:@"/usr/bin/osascript"];
    [task setArguments:@[@"-e", script]];

    NSPipe *outPipe = [NSPipe pipe];
    [task setStandardOutput:outPipe];
    [task setStandardError:[NSPipe pipe]]; /* swallow "User cancelled" noise */

    @try {
        [task launch];
    } @catch (NSException *e) {
        return "";
    }

    NSData *data = [[outPipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    if ([task terminationStatus] != 0)
        return ""; /* user cancelled */

    NSString *out = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    out = [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (out == nil || [out length] == 0)
        return "";
    return std::string([out UTF8String]);
}

std::string file_dialog(const std::vector<std::pair<std::string, std::string>> &filetypes, bool save) {
    /* This old GLFW drives its own event loop and never calls -[NSApp run], so
       the in-process AppKit open/save panel cannot be displayed on modern
       macOS (-runModal returns immediately, a modal session tries to attach a
       sheet to the GLFW app and crashes, and -beginWithCompletionHandler:
       never presents). Instead we delegate to osascript, which runs the picker
       in its own process with a working event loop. */
    NSString *script;

    if (save) {
        script = @"POSIX path of (choose file name with prompt \"Save mesh as:\")";
    } else {
        /* Build an AppleScript list of allowed extensions, e.g. {"obj", "ply"} */
        NSMutableArray *quoted = [NSMutableArray new];
        for (size_t idx = 0; idx < filetypes.size(); ++idx) {
            NSString *ext = [NSString stringWithUTF8String: filetypes[idx].first.c_str()];
            [quoted addObject: [NSString stringWithFormat:@"\"%@\"", ext]];
        }
        NSString *typeList = [quoted componentsJoinedByString:@", "];
        script = [NSString stringWithFormat:
            @"POSIX path of (choose file with prompt \"Select a mesh:\" of type {%@})",
            typeList];
    }

    return run_osascript(script);
}

void chdir_to_bundle_parent() {
    NSString *path = [[[NSBundle mainBundle] bundlePath] stringByDeletingLastPathComponent];
    chdir([path fileSystemRepresentation]);
}

NAMESPACE_END(nanogui)
