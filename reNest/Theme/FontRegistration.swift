//
//  FontRegistration.swift
//  reNest
//
//  Registers the fonts in reNest/Fonts at launch, so no Info.plist entry is needed.
//  If a font file is missing, SwiftUI quietly falls back to the system font.
//

import CoreText
import Foundation

enum FontRegistration {
    static func registerBundledFonts() {
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [])
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
