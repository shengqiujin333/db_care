import Foundation
import Vision
import ImageIO
import CoreGraphics

guard CommandLine.arguments.count > 1 else {
    print("usage: ocr <image>")
    exit(2)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
      let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
    print("cannot load image at \(url.path)")
    exit(3)
}
print("image \(cg.width)x\(cg.height)")
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["zh-Hans", "en-US"]
request.usesLanguageCorrection = true
let handler = VNImageRequestHandler(cgImage: cg, options: [:])
do {
    try handler.perform([request])
    for o in (request.results ?? []) {
        if let c = o.topCandidates(1).first {
            print(String(format: "%.2f", c.confidence) + "\t" + c.string)
        }
    }
} catch {
    print("ocr error: \(error)")
    exit(4)
}
