import sys,glob,shutil
v=sys.argv[1]; d=[x for x in glob.glob("src/*/ViewController.swift")][0]; b=d.rsplit("/",1)[0]
if v=="old": shutil.copy("ci/PrinterOld.swift.txt",b+"/Printer.swift")
c=open(d,encoding="utf-8").read()
o="        self.progressView.isHidden = true\n"; assert c.count(o)==1
c=c.replace(o,o+'''
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) {
            let js = """
            (function(){try{document.body.innerHTML='<div dir="rtl" style="padding:80px 20px;font:22px sans-serif;background:#fff;color:#000"><h1>TEST INVOICE</h1>'+Array.from({length:60},function(_,i){return '<p>line '+(i+1)+'</p>'}).join('')+'</div>';
            window.webkit.messageHandlers.print.postMessage('print');return 'posted'}catch(e){return 'ERR '+e}})()
            """
            SultanCosmetics.webView.evaluateJavaScript(js) { r, e in
                NSLog("PRINTTEST js=%@ err=%@ url=%@", String(describing: r), String(describing: e), String(describing: SultanCosmetics.webView.url))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
                NSLog("PRINTTEST windows=%d presented=%@", w.count, String(describing: w.map { String(describing: $0.rootViewController?.presentedViewController) }))
            }
        }
''')
open(d,"w",encoding="utf-8").write(c)
