import AppKit
import WebKit
import Foundation

/// Exercise the production operator page in an invisible WebKit view, with
/// an ephemeral website store and a fetch stub: no real network or mixer.
@main @MainActor enum OperatorViewRegression {
    static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        guard CommandLine.arguments.count == 3 else { print("FAIL HTML and artifact directory required"); exit(1) }
        let html = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        try! FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let fixture: [String: Any] = [
            "show": "Concert QA", "scene": "Song One", "sceneID": "song-one", "timecode": "01:02:03:04",
            "publishedAt": Date().timeIntervalSince1970,
            "automation": "Armed", "clock": "Internal", "recording": true, "ltcMonitoring": true,
            "receivedTimecode": "01:02:03:03", "switcherConnected": true, "rehearsal": false,
            "switcherStatus": "Connected", "onAir": 1,
            "sources": [["id": 1, "name": "Wide", "operator": "Ola", "routesUsed": ["PROGRAM · M/E 1", "PREVIEW · M/E 2"], "plannedRoutes": ["AUX 3"]],
                        ["id": 2, "name": "Close", "operator": "Piotr", "routesUsed": ["AUX 7"], "plannedRoutes": ["PROGRAM · M/E 2"]]],
            "cues": [["camera": 1, "alternativeCamera": 0, "active": true, "remaining": 0, "notes": "Wide active instructions", "title": "Wide", "start": "01:02:03:00", "route": "Program · M/E 1"],
                     ["camera": 2, "alternativeCamera": 1, "active": false, "remaining": 5, "notes": "Alternative upcoming instructions", "title": "Close", "start": "01:02:08:00", "route": "Program · M/E 2"],
                     ["camera": 2, "alternativeCamera": 0, "active": true, "remaining": 0, "notes": "Other camera private instructions", "title": "Other", "start": "01:02:02:00", "route": "AUX 7"]],
            "markers": [["title": "Verse", "active": true, "timecode": "01:02:00:00", "frame": 100],
                        ["title": "Chorus", "active": false, "timecode": "01:03:00:00", "frame": 500, "remaining": 20]],
            "setlist": [["id": "song-one", "name": "Song One", "index": 1]]
        ]
        let json = String(data: try! JSONSerialization.data(withJSONObject: fixture), encoding: .utf8)!
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        // Match the server's seconds-since-epoch publication contract. Every
        // successful fixture state read represents a newly published snapshot.
        let networkFixture = "window.__fixture=" + json + #"""
        ;window.__requests=[];window.__fail=false;
        window.__principals={
          'Bearer fixture-monitor-token':{role:'director',canControl:false,readOnly:true,cameraID:null},
          'Bearer fixture-control-token':{role:'companion',canControl:true,readOnly:false,cameraID:null}
        };
        window.fetch=async(path,options)=>{
          window.__requests.push({path,options});
          if(window.__fail)throw Error('Fixture disconnected');
          const principal=window.__principals[options?.headers?.Authorization];
          const response=(status,data)=>({ok:status>=200&&status<300,status,json:async()=>data});
          if(!principal)return response(401,{accepted:false,error:'Invalid fixture credential'});
          if(path==='/api/session')return response(200,principal);
          if(path==='/api/control')return principal.canControl?response(202,{accepted:true}):response(403,{accepted:false,error:'This token permits monitoring only.'});
          if(path==='/api/state'){
            window.__fixture.publishedAt=Math.max(Date.now()/1000,window.__fixture.publishedAt+0.001);
            window.__fixture.access=principal;
            return response(200,window.__fixture);
          }
          return response(404,{accepted:false,error:'Unknown fixture endpoint'});
        };
        """#
        config.userContentController.addUserScript(.init(source: networkFixture, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: .init(x: 0, y: 0, width: 1024, height: 900), configuration: config)
        let window = NSWindow(contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = web
        web.loadHTMLString(html, baseURL: URL(string: "https://kosaedit-fixture.invalid/operator?token=fixture-monitor-token"))
        var checks = 0, failures = 0
        func evaluate(_ js: String) -> Any? {
            var done = false, result: Any?, error: Error?
            web.evaluateJavaScript(js) { value, failure in result = value; error = failure; done = true }
            let deadline = Date().addingTimeInterval(5)
            while !done && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.01)) }
            if let error { print("JAVASCRIPT ERROR: \(error)") }
            return result
        }
        func check(_ title: String, _ js: String) {
            checks += 1
            let passed = (evaluate(js) as? Bool) == true
            if passed { print("PASS \(title)") } else { failures += 1; print("FAIL \(title)") }
        }
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            if (evaluate("document.getElementById('tc')?.textContent") as? String) == "01:02:03:04" { break }
        }
        check("operator page initializes without a real network", "document.getElementById('tc').textContent==='01:02:03:04' && window.__requests.length>0")
        check("default view belongs to the first actual camera", "camera.value==='1' && el('camera-name').textContent==='CAM 1 · Wide' && el('operator-name').textContent==='Ola'")
        check("camera selector stays concrete while a separate all-camera mode remains available", "!document.getElementById('routes') && camera.options.length===2 && [...camera.options].every(x=>x.value!=='0') && el('operator-scope').options.length===2 && !allCameras()")
        check("only selected camera current outputs are visible", "el('camera-outputs').textContent.includes('PROGRAM · M/E 1') && el('camera-outputs').textContent.includes('PREVIEW · M/E 2') && !el('camera-outputs').textContent.includes('AUX 7') && !el('camera-outputs').textContent.includes('AUX 3')")
        check("operator clock and cue outputs retain large text", "(()=>{const card=el('cards').querySelector('.card'),notes=card.querySelector('.notes'),output=[...card.children].find(x=>x.textContent===window.__fixture.cues[0].route);return parseFloat(getComputedStyle(el('tc')).fontSize)>=70 && [...el('camera-outputs').children].every(x=>parseFloat(getComputedStyle(x).fontSize)>=24) && notes && parseFloat(getComputedStyle(notes).fontSize)>=25 && output && parseFloat(getComputedStyle(output).fontSize)>=27})()")
        check("regular operators do not see automation audio or technical status", "el('status').hidden && el('raw-ltc').hidden && el('switcher-status').hidden && getComputedStyle(el('controls')).display==='none'")
        check("current and possible alternative cues are shown for this operator", "el('cards').querySelectorAll('.card').length===2 && el('cards').textContent.includes('Wide active instructions') && el('cards').textContent.includes('Alternative camera') && !el('cards').textContent.includes('Other camera private instructions')")
        check("song markers and active instructions remain visible", "el('markers').querySelectorAll('.marker').length===2 && el('markers').querySelector('.active').textContent.includes('Verse') && el('cards').querySelector('.active').textContent.includes('NOW')")
        _ = evaluate("camera.value='2';camera.onchange()")
        check("camera change refreshes identity cues and outputs together", "el('camera-name').textContent==='CAM 2 · Close' && el('operator-name').textContent==='Piotr' && el('camera-outputs').textContent==='AUX 7' && !el('cards').textContent.includes('Wide active instructions')")
        check("direct operator link remembers the chosen camera", "new URL(location.href).searchParams.get('camera')==='2'")
        _ = evaluate("window.__fixture.sources[1].name='New Close Name';render(window.__fixture)")
        check("camera rename retains its stable selected ID", "camera.value==='2' && el('camera-name').textContent==='CAM 2 · New Close Name'")
        _ = evaluate("window.__fixture.sources[1].operator='New Operator';render(window.__fixture)")
        check("operator rename refreshes without resetting the camera", "camera.value==='2' && el('operator-name').textContent==='New Operator'")
        _ = evaluate("window.__fixture.sources[1].name='<img src=x onerror=window.__injected=true>';window.__fixture.cues[1].notes='<script>window.__injected=true</script>';render(window.__fixture)")
        check("untrusted camera names and notes remain plain text", "!window.__injected && !el('camera-name').querySelector('img') && !el('cards').querySelector('script') && el('camera-name').textContent.includes('<img')")
        _ = evaluate("setLanguage('pl')")
        check("Polish operator labels keep the selected camera", "camera.value==='2' && document.documentElement.lang==='pl' && el('cards').textContent.includes('TERAZ')")
        _ = evaluate("window.__fixture.switcherConnected=false;render(window.__fixture)")
        check("disconnected mixer never advertises stale camera tally", "el('camera-outputs').textContent==='—' && !el('status').hidden && el('status').textContent==='Status wyjść niedostępny'")
        _ = evaluate("window.__fixture.switcherConnected=true;render(window.__fixture)")
        check("mixer reconnect restores only the selected camera tally", "el('camera-outputs').textContent==='AUX 7' && el('status').hidden")
        _ = evaluate("window.__fixture.sources.splice(1,1);render(window.__fixture)")
        check("deleting selected camera safely falls back to remaining camera", "camera.value==='1' && el('camera-name').textContent==='CAM 1 · Wide' && !el('cards').textContent.includes('Other camera private instructions')")
        _ = evaluate("window.__savedSources=window.__fixture.sources;window.__fixture.sources=[];render(window.__fixture)")
        check("empty project does not expose all-camera instructions", "camera.disabled && el('camera-outputs').children.length===0 && el('cards').querySelectorAll('.card').length===0 && el('camera-name').textContent==='Brak kamer w projekcie'")
        _ = evaluate("window.__fixture.sources=window.__savedSources;render(window.__fixture)")
        check("adding the first camera restores a concrete operator selection", "camera.value==='1' && !camera.disabled && el('cards').querySelectorAll('.card').length===2")
        _ = evaluate("window.__fail=true;poll();void 0")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check("network failure clears tally and shows connection loss", "document.body.classList.contains('stale') && !el('status').hidden && el('status').textContent.includes('UTRACONO POŁĄCZENIE') && el('camera-outputs').children.length===0")
        _ = evaluate("window.__fail=false;poll();void 0")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check("network recovery refreshes camera instructions without reload", "!document.body.classList.contains('stale') && el('status').hidden && el('camera-outputs').textContent.includes('PROGRAM · M/E 1')")
        _ = evaluate("window.__fixture.cues[1].notes='Alternative upcoming instructions';render(window.__fixture)")
        check("route filter offers only this camera current and possible cues", "[...route.options].every(x=>!x.value.includes('AUX 7'))")
        for width in [375, 768, 1024] {
            web.frame.size = .init(width: width, height: 900)
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            check("operator page fits a \(width)px viewport", "document.documentElement.scrollWidth<=window.innerWidth+1")
        }
        web.frame.size = .init(width: 1024, height: 900)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        var snapshotDone = false
        web.takeSnapshot(with: nil) { image, error in
            if let image, let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) { try? png.write(to: output.appendingPathComponent("operator-web-pl.png")) }
            if let error { print("SNAPSHOT ERROR: \(error)") }
            snapshotDone = true
        }
        while !snapshotDone { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
        web.loadHTMLString(html, baseURL: URL(string: "https://kosaedit-fixture.invalid/operator?camera=2&control=1&token=fixture-monitor-token"))
        let monitorDeadline = Date().addingTimeInterval(10)
        while Date() < monitorDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            if (evaluate("document.getElementById('tc')?.textContent") as? String) == "01:02:03:04" { break }
        }
        check("control URL cannot promote an authenticated read-only monitor", "requestedControl && !control && window.__fixture.access.role==='director' && getComputedStyle(el('controls')).display==='none'")
        _ = evaluate("command({action:'arm'});void 0")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check("read-only control URL does not dispatch a show command", "!window.__requests.some(x=>x.path==='/api/control')")
        _ = evaluate("request('/api/control',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({action:'arm'})}).then(x=>window.__readOnlyReply=x);void 0")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check("read-only fixture principal also rejects direct control API access", "window.__readOnlyReply?.status===403 && window.__readOnlyReply?.data.accepted===false")
        web.loadHTMLString(html, baseURL: URL(string: "https://kosaedit-fixture.invalid/operator?camera=2&control=1&token=fixture-control-token"))
        let controlDeadline = Date().addingTimeInterval(10)
        while Date() < controlDeadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            if (evaluate("document.getElementById('tc')?.textContent") as? String) == "01:02:03:04" { break }
        }
        check("direct URL picks the requested operator camera", "camera.value==='2' && el('camera-name').textContent==='CAM 2 · Close'")
        check("authorized control URL retains transport tools and project-controlled status visibility", "control && getComputedStyle(el('controls')).display==='block' && el('operator-section-technicalStatus').hidden")
        check("state polling retains token authentication", "window.__requests[0].options.headers.Authorization==='Bearer fixture-control-token' && window.__fixture.access.role==='companion' && window.__fixture.access.canControl===true")
        _ = evaluate("command({action:'arm'});void 0")
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        check("authorized controls dispatch without bypassing authentication", "window.__requests.some(x=>x.path==='/api/control' && x.options.headers.Authorization==='Bearer fixture-control-token' && JSON.parse(x.options.body).action==='arm')")
        _ = evaluate("scopeOverride=null;window.__fixture.monitorViews={operatorScope:'allCameras',operatorSections:['cues','timecode','camera','song','outputs','markers','technicalStatus'],hiddenOperatorSections:['markers']};render(window.__fixture)")
        check("project all-camera mode retains every current and upcoming camera cue", "allCameras() && camera.disabled && el('cards').querySelectorAll('.card').length===3 && el('cards').textContent.includes('Other camera private instructions') && el('cards').querySelectorAll('.cue-camera').length===3")
        check("project section order changes the actual tablet DOM", "el('monitor-sections').firstElementChild.id==='operator-section-cues' && el('operator-section-markers').hidden && !el('operator-section-timecode').hidden")
        check("optional technical section follows project visibility", "!el('operator-section-technicalStatus').hidden && !el('raw-ltc').hidden && el('raw-ltc').textContent.includes('01:02:03:03')")
        _ = evaluate("window.__fixture.monitorViews.showCueNotes=false;window.__fixture.monitorViews.showCueCountdown=false;window.__fixture.monitorViews.showCueRoute=false;render(window.__fixture)")
        check("project cue fields control notes countdowns and routes independently", "!el('cards').querySelector('.notes') && !el('cards').querySelector('.count') && !el('cards').textContent.includes('Other camera private instructions') && el('cards').textContent.includes('Other')")
        _ = evaluate("el('operator-scope').value='selectedCamera';el('operator-scope').onchange()")
        check("tablet operator can return from broad queue to its own camera", "!allCameras() && !camera.disabled && camera.value==='2' && !el('cards').textContent.includes('Wide active instructions') && new URL(location.href).searchParams.get('view')==='camera'")
        checks += 1
        if !window.isVisible { print("PASS operator regression uses an invisible native window") } else { failures += 1; print("FAIL operator regression window was visible") }
        window.contentView = nil; window.close()
        print("\(checks) operator view checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
