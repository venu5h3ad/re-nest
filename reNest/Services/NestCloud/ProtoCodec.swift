//
//  ProtoCodec.swift
//  reNest
//
//  A tiny Protocol Buffers reader and writer, just enough for the handful of Google Home
//  "Foyer" messages reNest uses. Field numbers come from the foyer.proto file in
//  homebridge-nest-accfactory (Apache License 2.0, Mark Hulskamp).
//

import Foundation

nonisolated struct ProtoWriter {
    private(set) var bytes: [UInt8] = []

    var data: Data { Data(bytes) }

    private mutating func varintRaw(_ value: UInt64) {
        var v = value
        while v >= 0x80 {
            bytes.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        bytes.append(UInt8(v))
    }

    private mutating func tag(_ field: Int, wire: UInt64) {
        varintRaw(UInt64(field) << 3 | wire)
    }

    mutating func varint(_ field: Int, _ value: UInt64) {
        guard value != 0 else { return }          // proto3 leaves defaults off the wire
        tag(field, wire: 0)
        varintRaw(value)
    }

    mutating func bool(_ field: Int, _ value: Bool) {
        varint(field, value ? 1 : 0)
    }

    mutating func string(_ field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        let utf8 = Array(value.utf8)
        tag(field, wire: 2)
        varintRaw(UInt64(utf8.count))
        bytes.append(contentsOf: utf8)
    }

    /// Nested message. Written even when empty, because presence can matter.
    mutating func message(_ field: Int, _ build: (inout ProtoWriter) -> Void) {
        var inner = ProtoWriter()
        build(&inner)
        tag(field, wire: 2)
        varintRaw(UInt64(inner.bytes.count))
        bytes.append(contentsOf: inner.bytes)
    }
}

nonisolated struct ProtoReader {
    enum Value {
        case varint(UInt64)
        case bytes([UInt8])
        case fixed(UInt64)

        var string: String? {
            if case .bytes(let b) = self { return String(decoding: b, as: UTF8.self) }
            return nil
        }

        var int: Int? {
            if case .varint(let v) = self { return Int(truncatingIfNeeded: v) }
            return nil
        }

        var reader: ProtoReader? {
            if case .bytes(let b) = self { return ProtoReader(bytes: b) }
            return nil
        }
    }

    private let bytes: [UInt8]
    private var index = 0

    init(bytes: [UInt8]) { self.bytes = bytes }
    init(data: Data) { self.bytes = Array(data) }

    private mutating func varintRaw() -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count, shift < 64 {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        return nil
    }

    /// Next field, or nil at the end (or on malformed data).
    mutating func next() -> (field: Int, value: Value)? {
        guard index < bytes.count, let key = varintRaw() else { return nil }
        let field = Int(key >> 3)
        switch key & 7 {
        case 0:
            guard let v = varintRaw() else { return nil }
            return (field, .varint(v))
        case 1:
            guard index + 8 <= bytes.count else { return nil }
            var v: UInt64 = 0
            for i in 0..<8 { v |= UInt64(bytes[index + i]) << UInt64(8 * i) }
            index += 8
            return (field, .fixed(v))
        case 2:
            guard let length = varintRaw(), index + Int(length) <= bytes.count else { return nil }
            let slice = Array(bytes[index..<index + Int(length)])
            index += Int(length)
            return (field, .bytes(slice))
        case 5:
            guard index + 4 <= bytes.count else { return nil }
            var v: UInt64 = 0
            for i in 0..<4 { v |= UInt64(bytes[index + i]) << UInt64(8 * i) }
            index += 4
            return (field, .fixed(v))
        default:
            return nil
        }
    }

    /// Every field with the given number.
    func all(_ field: Int) -> [Value] {
        var copy = self
        copy.index = 0
        var found: [Value] = []
        while let item = copy.next() {
            if item.field == field { found.append(item.value) }
        }
        return found
    }

    func first(_ field: Int) -> Value? { all(field).first }
}
