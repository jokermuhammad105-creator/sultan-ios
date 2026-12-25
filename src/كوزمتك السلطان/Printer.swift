import UIKit
import WebKit

func printView(webView: WKWebView){
    let printController = UIPrintInteractionController.shared

    let printInfo = UIPrintInfo(dictionary:nil)
    printInfo.outputType = UIPrintInfo.OutputType.general
    printInfo.jobName = webView.url?.absoluteString ?? "فاتورة"
    printInfo.duplex = UIPrintInfo.Duplex.none
    printInfo.orientation = UIPrintInfo.Orientation.portrait
    printController.printInfo = printInfo

    // Hand the web view's own print formatter straight to the controller. The
    // previous approach wrapped it in a plain UIPrintPageRenderer(), which never
    // learns the content's real page count/height from the web view and can end
    // up presenting nothing at all (what we saw: tapping "طباعة" did nothing).
    // printFormatter is the documented, reliable way to print a WKWebView.
    printController.printFormatter = webView.viewPrintFormatter()
    printController.showsNumberOfCopies = true

    printController.present(animated: true, completionHandler: nil)
}
