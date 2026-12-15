import Foundation
import WebKit
import AppKit
import PDFKit
let ev="On identical prompts, persona ratings rose while task accuracy fell. Separate blinded raters scored each outcome."
let questionA="怎么把像角色和做对任务分开测"
let questionB="改写后应该换哪一层"
let answerA=["这篇里，同一批回答听着更像角色，任务正确率却降了。","你可以把同一批回答打乱，分两组盲评，一组只看像不像角色，另一组按标准答案看有没有做对任务。"]
let answerB=["这篇只比较角色评分和答题正确率，没做逐层干预，回答不了改写后该换哪一层。","要判断改写是否改变了最佳干预位置，可以固定问题、向量强度和评分标准，对原句和改写句逐层扫描，再比两条曲线。"]
final class TestAPI:URLProtocol {
    static var mode="ok"
    static var calls=0
    static var seen=[[String:Any]]()
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func startLoading(){
        precondition(request.url?.host=="api.deepseek.com" && request.value(forHTTPHeaderField:"Authorization")=="Bearer isolated-fixture")
        var bytes=request.httpBody ?? Data()
        if let stream=request.httpBodyStream {
            stream.open();defer{stream.close()}
            var buf=[UInt8](repeating:0,count:8192)
            while true {let n=stream.read(&buf,maxLength:buf.count);if n<=0{break};bytes.append(contentsOf:buf.prefix(n))}
        }
        let body=try! JSONSerialization.jsonObject(with:bytes) as! [String:Any]
        let messages=body["messages"] as! [[String:String]]
        let english=AppLanguage.current.english
        precondition(messages.first!["content"]!.contains("natural English")==english)
        let value=messages.last!["content"]!
        let data=try! JSONSerialization.jsonObject(with:Data(value.utf8)) as! [String:Any]
        precondition(!value.contains("DO_NOT_SHARE"))
        if data["records"] != nil || data["question"] != nil {
            let obj=english ? (data["records"] == nil ? ["answer":"Compare persona and accuracy separately."] : ["text":"You are comparing persona ratings and task accuracy."]) : data["records"] == nil ? ["answer":"这两项分开看，能从后半段找出差异。","observation":"我现在用两组独立评分比较长对话的人格和准确率"] : ["text":"你在用两组独立评分，想分清长对话里人格的变化和答题准确率的变化。"]
            let content=String(decoding:try! JSONSerialization.data(withJSONObject:obj),as:UTF8.self)
            let result=try! JSONSerialization.data(withJSONObject:["choices":[["message":["content":content]]]])
            client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
            client?.urlProtocol(self,didLoad:result);client?.urlProtocolDidFinishLoading(self);return
        }
        precondition(value.contains(ev))
        Self.calls+=1;Self.seen.append(data)
        let mode=Self.mode
        let first=value.contains(questionA)
        let phrases=english ? ["Persona scores rose on the same prompts where accuracy fell.","Have one group score persona and another score task accuracy."] : first ? answerA:answerB
        let words=english ? ["persona","accuracy"] : first ? ["像角色","做对任务"]:["哪一层","改写"]
        var out=(0..<2).map{["source":0,"text":phrases[$0],"focus":words[$0]] as [String:Any]}
        if mode=="badref" {out[0]["source"]=9}
        if mode=="generic" {out[0]["text"]="这篇很有启发，值得一读。"}
        if mode=="empty"{out=[]}
        if mode=="stale"{Thread.sleep(forTimeInterval:0.5)}
        let content=mode=="blank" ? "" : String(decoding:try! JSONSerialization.data(withJSONObject:["lines":out]),as:UTF8.self)
        let result=try! JSONSerialization.data(withJSONObject:["choices":[["message":["content":content]]]])
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:Int(mode) ?? 200,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:result)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading(){}
}
@main struct Probe {
 @MainActor static func main() async throws {
    UserDefaults.standard.set("zh", forKey: AppLanguage.key)
    setbuf(stdout,nil);_=NSApplication.shared
    precondition(URLProtocol.registerClass(TestAPI.self))
    let db=LibraryStore()
    db.state.proactive=false;db.state.intelligent=true;db.state.modelPermission=true
    precondition(db.isolated && db.hasChatKey)
    let s=db.space
    let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent()
    let c=PrototypeWeb.Coordinator(db:db,action:{_,_ in})
    config.userContentController.add(c,name:"native")
    let web=WKWebView(frame:NSRect(x:0,y:0,width:850,height:620),configuration:config)
    web.navigationDelegate=c;c.view=web
    let dir=URL(fileURLWithPath:CommandLine.arguments[2])
    web.loadFileURL(dir.appendingPathComponent("index.html"),allowingReadAccessTo:dir)
    for _ in 0..<100 where !c.ready {try await Task.sleep(for:.milliseconds(100))}
    let first=Candidate(id:"A",title:"Two scores",authors:"Synthetic",year:2025,abstract:ev,url:"https://example.invalid/A",evidence:ev,locator:"摘要",short:0.9,long:0.8,score:0.87,passages:[Passage(page:2,purpose:"评价与观察",quote:"DO_NOT_SHARE")])
    var second=first;second.id="B";second.title="Alternate";second.url="https://example.invalid/B";second.score=0.3
    @MainActor func select(_ question:String,_ paper:Candidate) {
        let run=Run(space:s,intent:question,queries:["research methods"],required:"",alpha:0.7,encoder:E5.name,papers:paper.id=="A" ? [paper,second]:[paper],warning:"",profileSignature:db.profileSignature(s))
        db.currentRun=run;db.state.runs.append(run);db.appendJournal(run,paper:paper,automatic:false)
        db.state.chats.append(Entry(space:s,role:"assistant",text:"尚未生成",paper:paper,recommendationRunID:run.id))
    }
    @MainActor func waitNote() async throws {
        for _ in 0..<120 where db.noteTask != nil {try await Task.sleep(for:.milliseconds(50))}
        precondition(db.noteTask==nil)
        c.publish();try await Task.sleep(for:.milliseconds(220))
    }
    for (question,expected) in [(questionA,answerA),(questionB,answerB)] {
        select(question,first);db.refreshPick();db.refreshPick()
        try await waitNote()
        let note=db.currentRun?.pick?.chatSummary ?? ""
        guard note==expected.joined(separator:"\n\n") else{print("invalid",db.noteStatus);throw Failure.message("mismatch")}
        precondition(db.state.journals?.last?.summary==note && db.state.journals?.last?.sources.first?.quote==ev && db.state.chats.last?.text==note)
        precondition(db.currentRun?.papers.map{$0.score}==[0.87,0.3])
        let text=try await web.evaluateJavaScript("document.querySelector('.top-paper').innerText") as! String
        precondition(expected.allSatisfy(text.contains))
        let inJournal=try await web.evaluateJavaScript("document.querySelector('.top-paper [data-action=journal]').click();document.querySelector('.journal').innerText") as! String
        precondition(expected.allSatisfy(inJournal.contains) && inJournal.contains(ev) && inJournal.contains(question))
        _=try await web.evaluateJavaScript("document.querySelector('nav [data-page=home]').click();true")
        print("MOCK home and journal",question,note)
    }
    precondition(TestAPI.calls==2)
    for mode in ["401","402","500","empty","blank","badref","generic"] {
        TestAPI.mode=mode
        select(questionA,first);db.refreshPick();try await waitNote()
        precondition(db.currentRun?.papers.map{$0.id}==["A","B"] && db.currentRun?.papers.map{$0.score}==[0.87,0.3])
        precondition(db.currentRun?.pick?.chatSummary==nil && db.currentRun?.pick?.evidence==ev && !db.noteStatus.isEmpty)
        let state=try await web.evaluateJavaScript("document.querySelector('.top-paper').textContent.includes('Separate blinded')&&!!document.querySelector('[data-action=whyPaper]')") as? Bool
        precondition(state==true)
        print("MOCK failure",mode,db.noteStatus)
    }
    TestAPI.mode="ok"
    _=try await web.evaluateJavaScript("document.querySelector('[data-action=whyPaper]').click();true")
    try await Task.sleep(for:.milliseconds(200));try await waitNote()
    precondition(db.currentRun?.pick?.chatSummary==answerA.joined(separator:"\n\n"))
    print("PASS retry via WKWebView")
    TestAPI.mode="stale"
    select(questionA,first);let old=db.currentRun!.id;db.refreshPick()
    try await Task.sleep(for:.milliseconds(130))
    precondition(db.noteTask != nil)
    TestAPI.mode="ok"
    select(questionB,second);db.refreshPick();try await waitNote()
    try await Task.sleep(for:.milliseconds(700))
    precondition(db.currentRun?.pick?.id=="B" && db.currentRun?.pick?.chatSummary==answerB.joined(separator:"\n\n"))
    precondition(db.state.runs.first{$0.id==old}?.pick?.chatSummary==nil)
    let before=TestAPI.calls
    db.state.modelPermission=false
    select(questionA,first);db.refreshPick();try await waitNote()
    precondition(db.noteStatus.contains("API Key") && TestAPI.calls==before)
    var bare=first;bare.abstract="";bare.evidence=""
    select(questionA,bare);db.refreshPick();try await waitNote()
    precondition(TestAPI.calls==before && db.noteStatus.contains("只有题录"))
    print("PASS delayed A to B, no key and no evidence; requests captured",before)
    let fm=FileManager.default
    let testRoot=db.root.resolvingSymlinksInPath()
    let folder=testRoot.appendingPathComponent("Papers")
    let cache=testRoot.appendingPathComponent("PaperCache")
    for f in [folder,cache]{try fm.createDirectory(at:f,withIntermediateDirectories:true)}
    let f=db.addFolder(folder,owned:false,external:false)
    let page=NSTextView(frame:NSRect(x:0,y:0,width:420,height:630))
    page.string="Abstract\n"+ev+"\nIntroduction: this is a synthetic study for a constrained test."
    let pdf=page.dataWithPDF(inside:page.bounds)
    let digest=hash(pdf)
    var synthetic=first;synthetic.title="../../Do not overwrite";synthetic.cachedFile=digest+".pdf";synthetic.revision=digest
    try pdf.write(to:cache.appendingPathComponent(digest+".pdf"))
    select(questionA,synthetic);c.publish()
    try await Task.sleep(for:.milliseconds(250))
    let run=db.currentRun!
    precondition(db.suggestDestination(run,synthetic)==f)
    _=try await web.evaluateJavaScript("document.querySelector('[data-action=declinePaper]').click();true")
    try await Task.sleep(for:.milliseconds(200))
    precondition(!db.isRead(synthetic,s) && db.state.deferredPapers != nil && db.state.read.isEmpty)
    let empty=try fm.contentsOfDirectory(atPath:folder.path);precondition(empty.isEmpty)
    _=try await web.evaluateJavaScript("document.querySelector('[data-action=offerAgain]').click();document.querySelector('[data-action=downloadPaper]').click();true")
    for _ in 0..<80 {try await Task.sleep(for:.milliseconds(60));if db.acceptingInput && !db.notice.isEmpty{break}}
    print("download",db.notice)
    let files=try fm.contentsOfDirectory(atPath:folder.path);precondition(files.count==1)
    let saved=folder.appendingPathComponent(files[0]);let savedData=try Data(contentsOf:saved)
    precondition(savedData==pdf && db.isRead(synthetic,s) && db.state.materials.last?.authorConfirmed != true)
    await db.downloadPaper(synthetic,runID:run.id,folderID:f)
    let again=try fm.contentsOfDirectory(atPath:folder.path);precondition(again==files)
    let restarted=LibraryStore(root:testRoot)
    precondition(restarted.isRead(synthetic,s))
    restarted.deselectFolder(f);precondition(!restarted.isRead(synthetic,s))
    let other=testRoot.appendingPathComponent("Moved.pdf")
    try fm.moveItem(at:saved,to:other)
    precondition(!db.isRead(synthetic,s))
    let keep=Data("untouched".utf8)
    try keep.write(to:saved)
    try fm.setAttributes([.modificationDate:Date(timeIntervalSince1970:400)],ofItemAtPath:saved.path)
    await db.downloadPaper(synthetic,runID:run.id,folderID:f)
    let check=try Data(contentsOf:saved);precondition(check==keep && !db.isRead(synthetic,s))
    db.state.read.append(Mark(space:s,work:synthetic.id,title:synthetic.title))
    precondition(!db.isRead(synthetic,s))
    print("PASS WK download, decline, restart, removal, collision, legacy mark, folder scope")
    var direct=second
    direct.semanticProfile=SemanticProfile(problem:"",method:"",setup:"",result:"",limits:"",evidence:[],conditions:[],relevance:"direct")
    var otherRun=run;otherRun.papers=[first,direct]
    precondition(otherRun.pick?.id=="B" && otherRun.papers.first?.score==0.87)
    otherRun.papers=[first];precondition(otherRun.pick?.id=="A")
    db.state.modelPermission=true
    db.state.spaces.append(Workspace(id:"test-focus",name:"长对话",routes:[]))
    db.currentRun=nil;db.space="test-focus"
    db.state.materials.append(Material(id:"blocked",space:"test-focus",kind:"note",title:"private",source:"a",original:"DO_NOT_SHARE",file:nil,authorConfirmed:true,folderID:f))
    db.state.cards.append(Card(space:"test-focus",topic:"private",body:"DO_NOT_SHARE",use:"",sources:["blocked"]))
    let factual="我现在用两组独立评分比较长对话的人格和准确率"
    await db.colleagueReply(factual)
    db.semanticTask?.cancel()
    precondition(db.state.materials.contains{$0.original==factual})
    db.saveObservation("我在做一个没有说过的实验",in:factual,space:s)
    db.saveObservation(factual,in:"如果"+factual,space:s)
    precondition(db.state.materials.filter{$0.original==factual}.count==1)
    precondition(db.state.cards.contains(where:{$0.body==factual}))
    precondition(!db.outline(true).joined().contains("DO_NOT_SHARE"))
    c.publish();try await Task.sleep(for:.milliseconds(200))
    _=try await web.evaluateJavaScript("document.querySelector('nav [data-page=memory]').click();true")
    try await Task.sleep(for:.milliseconds(600));c.publish()
    try await Task.sleep(for:.milliseconds(220))
    let overview=try await web.evaluateJavaScript("document.querySelector('.overview').innerText") as! String
    print("MOCK overview",overview)
    precondition(overview.contains("想分清") && !overview.contains("DO_NOT_SHARE"))
    print("PASS direct priority, grounded chat memory and overview in WKWebView")
    let previousSignature=db.overviewSignature()
    db.language = .en
    precondition(previousSignature != db.overviewSignature())
    db.refreshOverview()
    await db.overviewTask?.value
    precondition(db.overviewText().contains("You are comparing"))
    _=try await web.evaluateJavaScript("go('home');true")
    select("How can I separate persona from accuracy?",first)
    db.refreshPick()
    try await waitNote()
    precondition(db.currentRun?.pick?.chatSummary?.contains("Persona scores rose")==true)
    let entry=try await web.evaluateJavaScript("document.querySelector('.top-paper').innerText") as! String
    precondition(entry.contains("See evidence") && entry.contains("Persona scores rose"))
    await db.converse("Why did you recommend this paper?")
    precondition(db.state.chats.last?.text=="Compare persona and accuracy separately.")
    print("PASS English prompts, overview, evidence, follow-up and explanation (mock service)")
    exit(0)
 }
}
