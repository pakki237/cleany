import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

enum Support {
    static let upiID = "adish3518@okaxis"

    /// What UPI apps read from the QR code. The supporter chooses the amount.
    static let paymentLink = "upi://pay?pa=\(upiID)&pn=Adish%20K&cu=INR"

    static let qrCode: NSImage? = {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(paymentLink.utf8)
        filter.correctionLevel = "M"
        guard let code = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let image = CIContext().createCGImage(code, from: code.extent) else { return nil }
        return NSImage(cgImage: image, size: code.extent.size)
    }()
}

struct SupportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Buy me a coffee").font(.title.weight(.bold))
                Text("Hi, I'm Adish. I'm a student who makes games, websites and apps. If Cleany helped you, a coffee helps me keep building.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let code = Support.qrCode {
                // Always black on white, so phones can read it in dark mode too.
                Image(nsImage: code).resizable().interpolation(.none)
                    .frame(width: 200, height: 200)
                    .padding(14)
                    .background(.white, in: .rect(cornerRadius: 16))
                    .accessibilityLabel("UPI QR code for \(Support.upiID)")
            }
            VStack(spacing: 8) {
                Text("Scan with GPay, PhonePe, Paytm or any UPI app").font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Text(Support.upiID).fontWeight(.medium).textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy") {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(Support.upiID, forType: .string)
                    }
                    .buttonStyle(TextButtonStyle())
                    .underline()
                }
            }
            Button("Done") { dismiss() }
                .buttonStyle(MainButtonStyle())
                .keyboardShortcut(.cancelAction)
        }
        .padding(28)
        .frame(width: 360)
        .background(Theme.canvas)
    }
}

struct SupportButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    var title = "Buy Me a Coffee"

    var body: some View {
        Button {
            // Also used by the menu bar widget, where the window may be closed.
            openWindow(id: "main")
            NSApp.activate()
            model.showsSupport = true
        } label: {
            Label(title, systemImage: "cup.and.saucer.fill")
        }
        .buttonStyle(TextButtonStyle())
        .focusEffectDisabled() // it would otherwise be outlined every time the app opens
    }
}
