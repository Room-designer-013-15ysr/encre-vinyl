#!/bin/bash
# Build a native WidgetKit extension for the existing rootless app.
set -euo pipefail
APP="$1"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
EXT="$APP/PlugIns/EncreVinylWidget.appex"
mkdir -p "$EXT"
cat > "$WORK/MediaBridge.h" <<'HEADER'
#import <Foundation/Foundation.h>
void EVReadSpotify(void (^ _Nonnull completion)(NSString * _Nullable title, NSString * _Nullable artist, NSData * _Nullable artwork, BOOL playing));
HEADER
cat > "$WORK/MediaBridge.m" <<'OBJC'
#import "MediaBridge.h"
#import <dlfcn.h>
#import <CoreFoundation/CoreFoundation.h>
typedef void (*InfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*SourceFn)(dispatch_queue_t, void (^)(CFStringRef));
void EVReadSpotify(void (^completion)(NSString *, NSString *, NSData *, BOOL)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static void *handle;
        static dispatch_once_t once;
        dispatch_once(&once, ^{handle=dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);});
        InfoFn infoFn=handle?(InfoFn)dlsym(handle,"MRMediaRemoteGetNowPlayingInfo"):NULL;
        SourceFn sourceFn=handle?(SourceFn)dlsym(handle,"MRMediaRemoteGetNowPlayingApplicationDisplayID"):NULL;
        if(!infoFn||!sourceFn){completion(nil,nil,nil,NO);return;}
        __block BOOL gotInfo=NO,gotSource=NO,finished=NO;
        __block NSDictionary *info=nil;
        __block NSString *source=nil;
        void (^finish)(void)=^{
            if(finished||!gotInfo||!gotSource)return;
            finished=YES;
            NSString *title=info[@"kMRMediaRemoteNowPlayingInfoTitle"];
            NSString *artist=info[@"kMRMediaRemoteNowPlayingInfoArtist"];
            NSData *data=info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
            NSNumber *rate=info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
            if(![source.lowercaseString containsString:@"spotify"]||![title isKindOfClass:NSString.class]||!title.length){completion(nil,nil,nil,NO);return;}
            completion(title,[artist isKindOfClass:NSString.class]?artist:nil,[data isKindOfClass:NSData.class]?data:nil,[rate respondsToSelector:@selector(doubleValue)]&&rate.doubleValue>0);
        };
        infoFn(dispatch_get_main_queue(),^(CFDictionaryRef d){if(finished)return;info=d?[(__bridge NSDictionary*)d copy]:nil;gotInfo=YES;finish();});
        sourceFn(dispatch_get_main_queue(),^(CFStringRef s){if(finished)return;source=s?[(__bridge NSString*)s copy]:nil;gotSource=YES;finish();});
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{if(!finished){finished=YES;completion(nil,nil,nil,NO);}});
    });
}
OBJC
cat > "$WORK/Widget.swift" <<'SWIFT'
import SwiftUI
import WidgetKit
import UIKit

struct VinylEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let artwork: UIImage?
    let playing: Bool
    let hasTrack: Bool
    static var empty: Self { Self(date: Date(), title: "Nothing playing", artist: "Open Spotify", artwork: nil, playing: false, hasTrack: false) }
    static var sample: Self { Self(date: Date(), title: "Midnight in the Library", artist: "Preview", artwork: nil, playing: true, hasTrack: true) }
}
struct VinylProvider: TimelineProvider {
    func placeholder(in context: Context) -> VinylEntry { .sample }
    func getSnapshot(in context: Context, completion: @escaping (VinylEntry) -> Void) {
        if context.isPreview { completion(.sample) } else { read(completion) }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VinylEntry>) -> Void) {
        read { entry in
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(300))))
        }
    }
    private func read(_ completion: @escaping (VinylEntry) -> Void) {
        EVReadSpotify { title, artist, artwork, playing in
            guard let title = title, !title.isEmpty else { completion(.empty); return }
            var image: UIImage? = nil
            if let artwork = artwork, let original = UIImage(data: artwork) {
                let size = CGSize(width: 160, height: 160)
                image = UIGraphicsImageRenderer(size: size).image { _ in original.draw(in: CGRect(origin: .zero, size: size)) }
            }
            completion(VinylEntry(date: Date(), title: title, artist: artist ?? "Spotify", artwork: image, playing: playing, hasTrack: true))
        }
    }
}
private let olive = Color(red: 81/255, green: 76/255, blue: 64/255)
private let cream = Color(red: 237/255, green: 228/255, blue: 216/255)
private let gold = Color(red: 214/255, green: 198/255, blue: 175/255)
struct RecordView: View {
    let entry: VinylEntry
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width * 0.82, g.size.height * 0.94)
            ZStack(alignment: .topLeading) {
                ZStack {
                    Circle().fill(Color(red: 0.08, green: 0.07, blue: 0.06))
                    ForEach(0..<13) { i in
                        Circle().stroke(cream.opacity(0.14), lineWidth: 0.6).padding(CGFloat(i) * d * 0.022 + d * 0.025)
                    }
                    if let artwork = entry.artwork {
                        Image(uiImage: artwork).resizable().scaledToFill().frame(width: d * 0.43, height: d * 0.43).clipShape(Circle())
                    } else {
                        Circle().fill(gold).frame(width: d * 0.43, height: d * 0.43)
                        Text("ER").font(.system(size: d * 0.14, design: .serif)).foregroundColor(olive)
                    }
                    Circle().fill(.black.opacity(0.8)).frame(width: d * 0.028, height: d * 0.028)
                }.frame(width: d, height: d).position(x: g.size.width * 0.44, y: g.size.height * 0.5)
                Path { p in
                    p.move(to: CGPoint(x: g.size.width * 0.89, y: g.size.height * 0.12))
                    p.addLine(to: CGPoint(x: g.size.width * 0.88, y: g.size.height * 0.37))
                    p.addLine(to: CGPoint(x: g.size.width * (entry.hasTrack ? 0.69 : 0.94), y: g.size.height * 0.68))
                }.stroke(gold, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                Circle().fill(gold).frame(width: 11, height: 11).position(x: g.size.width * 0.89, y: g.size.height * 0.12)
            }
        }
    }
}
struct VinylWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: VinylEntry
    var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.system(size: family == .systemSmall ? 12 : 17, weight: .semibold, design: .serif)).lineLimit(2)
            Text(entry.artist).font(.system(size: 11)).opacity(0.75).lineLimit(1)
            if family != .systemSmall {
                Label(entry.hasTrack ? (entry.playing ? "Playing" : "Paused") : "Waiting for Spotify", systemImage: entry.playing ? "waveform" : "pause.circle").font(.caption2).foregroundColor(gold)
            }
        }.foregroundColor(cream).frame(maxWidth: .infinity, alignment: .leading)
    }
    var content: some View {
        Group {
            if family == .systemSmall {
                VStack(spacing: 3) { RecordView(entry: entry); details }
            } else {
                HStack(spacing: 10) { RecordView(entry: entry).frame(maxWidth: 145); details }
            }
        }.padding(10)
    }
    var body: some View {
        if #available(iOS 17.0, *) { content.containerBackground(olive, for: .widget) }
        else { content.background(olive) }
    }
}
@main struct EncreVinylWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EncreVinylWidget", provider: VinylProvider()) { entry in
            VinylWidgetView(entry: entry)
        }.configurationDisplayName("Encre Vinyl")
         .description("A vintage record player showing the latest available Spotify metadata.")
         .supportedFamilies([.systemSmall, .systemMedium])
    }
}
SWIFT
cat > "$EXT/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.encreroyale.vinyl.widget</string>
<key>CFBundleExecutable</key><string>EncreVinylWidget</string>
<key>CFBundleName</key><string>Encre Vinyl Widget</string>
<key>CFBundleDisplayName</key><string>Encre Vinyl</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
<key>CFBundlePackageType</key><string>XPC!</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>MinimumOSVersion</key><string>15.0</string>
<key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
<key>NSExtension</key><dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict></plist>
PLIST
xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -isysroot "$SDK" -fobjc-arc -fblocks -fapplication-extension -c "$WORK/MediaBridge.m" -o "$WORK/MediaBridge.o"
xcrun --sdk iphoneos swiftc -target arm64-apple-ios15.0 -sdk "$SDK" -parse-as-library -application-extension -import-objc-header "$WORK/MediaBridge.h" "$WORK/Widget.swift" "$WORK/MediaBridge.o" -o "$EXT/EncreVinylWidget"
chmod 755 "$EXT/EncreVinylWidget"
ldid -SSources/entitlements.plist "$EXT/EncreVinylWidget"
plutil -lint "$EXT/Info.plist"
