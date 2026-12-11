// cbox-mic — the Mac's microphone for voice input in cbox containers.
//
//   cbox-mic           records until SIGTERM or until stdout closes: raw audio,
//                      16 kHz, mono, signed 16-bit little-endian, on stdout
//   cbox-mic --check   records 0.2 s and prints the loudest level heard
//
// warden runs it with this fixed argv only, for containers granted voice input
// (see "mic" in cbox.sh). Homebrew builds it with claudebox:
//   swiftc -O -swift-version 5 -o cbox-mic cbox-mic.swift

import AVFoundation
import Foundation

let check = CommandLine.arguments.dropFirst().first == "--check"
if CommandLine.arguments.count > (check ? 2 : 1) {
    FileHandle.standardError.write("usage: cbox-mic [--check]\n".data(using: .utf8)!)
    exit(2)
}

func fail(_ text: String) -> Never {
    FileHandle.standardError.write("\(text)\n".data(using: .utf8)!)
    exit(1)
}

// A closed stdout ends the recording (write fails) instead of killing us silently.
signal(SIGPIPE, SIG_IGN)

// Microphone access: macOS asks once, for the app cbox runs in (the terminal).
switch AVCaptureDevice.authorizationStatus(for: .audio) {
case .authorized:
    break
case .notDetermined:
    let asked = DispatchSemaphore(value: 0)
    var granted = false
    AVCaptureDevice.requestAccess(for: .audio) { ok in
        granted = ok
        asked.signal()
    }
    asked.wait()
    if !granted {
        fail("microphone access was not allowed — System Settings → Privacy & Security → Microphone: turn on your terminal app")
    }
default:
    fail("microphone access is off for this terminal app — System Settings → Privacy & Security → Microphone")
}

let engine = AVAudioEngine()
let input = engine.inputNode
let inFormat = input.outputFormat(forBus: 0)
if inFormat.sampleRate <= 0 || inFormat.channelCount == 0 {
    fail("no microphone found")
}
guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true),
      let converter = AVAudioConverter(from: inFormat, to: outFormat) else {
    fail("cannot convert the microphone's audio (\(inFormat))")
}
converter.downmix = true

var peak: Int32 = 0

input.installTap(onBus: 0, bufferSize: 4096, format: inFormat) { buffer, _ in
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / inFormat.sampleRate) + 64
    guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return }
    var given = false
    var error: NSError?
    let status = converter.convert(to: out, error: &error) { _, inputStatus in
        if given {
            inputStatus.pointee = .noDataNow
            return nil
        }
        given = true
        inputStatus.pointee = .haveData
        return buffer
    }
    if status == .error {
        fail("audio conversion failed: \(error?.localizedDescription ?? "unknown")")
    }
    let frames = Int(out.frameLength)
    guard frames > 0, let samples = out.int16ChannelData?[0] else { return }
    if check {
        for i in 0..<frames {
            peak = max(peak, abs(Int32(samples[i])))
        }
        return
    }
    let bytes = frames * 2
    samples.withMemoryRebound(to: UInt8.self, capacity: bytes) { raw in
        var off = 0
        while off < bytes {
            let n = write(STDOUT_FILENO, raw + off, bytes - off)
            if n <= 0 {
                exit(0)  // the container stopped listening
            }
            off += n
        }
    }
}

do {
    try engine.start()
} catch {
    fail("cannot start the microphone: \(error.localizedDescription)")
}

if check {
    // The first buffers after the start can be empty: listen a little longer.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        engine.stop()
        print("level \(Int(Double(peak) * 100 / 32767))%")
        exit(0)
    }
}
signal(SIGTERM, SIG_DFL)
dispatchMain()
