import SwiftUI
import AppKit
import WebKit
import PDFKit
import Combine
import UniformTypeIdentifiers

struct PrototypeRoot:View {
 @EnvironmentObject var db:LibraryStore
 @State var editor=""
 @State var material:Material?
 @State var memory:Material?
 @State var advanced=false
 var body:some View {
  PrototypeWeb(db:db){action,id in
   switch action {
   case "folder":presentFolderPicker(db)
   case "files":
    let panel=NSOpenPanel()
    panel.allowsMultipleSelection=true
    panel.canChooseDirectories=false
    panel.message=db.state.modelPermission ? L("原件保留在本机。DeepSeek 会接收允许分析的文件名和内容片段。","Originals stay in place. DeepSeek receives file names and excerpts you allow.") : L("原件留在原处，只把副本保存到本机。","Originals stay in place. Copies are saved on this Mac.")
    panel.allowedContentTypes=["pdf","doc","docx","txt","md","markdown","rtf","webloc","url"].compactMap{UTType(filenameExtension:$0)}
    panel.begin{result in
     guard result == .OK else{return}
     Task{await db.importDocuments(panel.urls)}
    }
   case "settings":editor="settings"
   case "material":if let m=db.state.materials.first(where:{$0.id==id}){if m.kind=="link"{openURL(m.original)}else{material=m}}
   case "memory":memory=db.state.materials.first{$0.id==id}
   case "advanced":advanced=true
   default:break
   }
  }
  .sheet(isPresented:Binding(get:{!editor.isEmpty},set:{if !$0{editor=""}})){EditorSheet(kind:editor).environmentObject(db)}
  .sheet(item:$material){m in MaterialView(material:m).environmentObject(db)}
  .sheet(item:$memory){m in MemoryEditor(material:m).environmentObject(db)}
  .sheet(isPresented:$advanced){VStack{HStack{Text("推荐诊断").font(.headline);Spacer();Button("关闭"){advanced=false}}.padding();DisclosureGroup("文件夹整理详情"){FolderDiagnosticsView().frame(maxHeight:230)}.padding(.horizontal);ResearchView()}.frame(width:1050,height:700).environmentObject(db)}
  .onAppear{
   guard !db.loadFailed else{return}
   db.state.intelligent=true
   if db.state.modelPermissionChoice==nil && !db.state.modelPermission && !db.key.isEmpty {db.setModelPermission(true)}
   db.configureProactive()
  }
  .onDisappear{db.overviewTask?.cancel();db.resetNote();db.proactiveTask?.cancel();db.proactiveTask=nil;db.pauseFolder();db.semanticTask?.cancel()}
 }
}
struct PrototypeWeb:NSViewRepresentable {
 @ObservedObject var db:LibraryStore
 let action:(String,String)->Void
 func makeCoordinator()->Coordinator{Coordinator(db:db,action:action)}
 func makeNSView(context:Context)->WKWebView{
  let config=WKWebViewConfiguration();config.userContentController.add(context.coordinator,name:"native")
  let view=WKWebView(frame:.zero,configuration:config);view.navigationDelegate=context.coordinator
  view.setValue(false,forKey:"drawsBackground");context.coordinator.view=view
  let url=Bundle.main.resourceURL!.appendingPathComponent("Web/index.html")
  view.loadFileURL(url,allowingReadAccessTo:url.deletingLastPathComponent())
  return view
 }
 func updateNSView(_ view:WKWebView,context:Context){context.coordinator.publish()}
 @MainActor final class Coordinator:NSObject,WKScriptMessageHandler,WKNavigationDelegate {
  let db:LibraryStore;let action:(String,String)->Void
  weak var view:WKWebView?
  var shelfKey:ShelfRanking?
  var localEnglish = AppLanguage.current.english
  var localResults=[String:(String,String)]()
  // Offline labels are only for the shelf. They never enter memory, reading records or model input.
  func localReason(_ m:Material)->String {
   guard m.assessment==nil,!m.original.isEmpty,!["artifact","archive"].contains(m.origin ?? "") else{return ""}
   if m.kind=="link" {return m.locator?.contains("OpenAlex")==true ? L("已按公开论文编号核对题目。","Title verified using a public paper identifier."):""}
   guard m.file != nil else{return ""}
   if let cached=localResults[m.id],cached.0 == m.original.prefix(40) {return cached.1}
   let sample=String(m.original.prefix(8000))
   let reason:String
   if m.kind=="paper" && (m.work != nil || sample.range(of:#"(?i)\b(?:abstract|references|introduction|proceedings|journal)\b|摘要|参考文献"#,options:.regularExpression) != nil) {
    reason=L("本机从正文或论文编号识别，作为研究参考。","Identified locally from the text or a paper identifier.")
   } else if m.kind=="note" && sample.range(of:#"(?i)研究笔记|研究问题|研究方法|研究主题|研究方向|读书笔记|文献综述|文献笔记|实验设计|实验方案|对照实验|研究假设|阅读笔记|研究计划|研究记录|研究思路|研究假说|研究结果|研究项目|研究目标|研究结论|研究进展|研究动机|(?:比较|对照|评估|验证|分析).{0,60}(?:准确率|效果|差异|性能|模型|实验|指标|稳定性|方法|偏差|误差|算法|检索)|(?:研究|实验|论文|模型|课题|检索|方法).{0,20}(?:补记|观察|复盘|记录|笔记|假设|比较)|research (?:notes|question|hypothesis)|experimental design"#,options:.regularExpression) != nil {
    reason=L("本机识别到研究问题或方法记录。作为参考资料保留，不推断作者和立场。","Research question or method detected locally. Kept as a reference without assuming authorship.")
   } else {reason=""}
   localResults[m.id]=(String(m.original.prefix(40)),reason)
   return reason
  }
  var shelfTask:Task<Void,Never>?
  var picks=[[String:String]]()
  func refreshShelf(){
   guard !db.folderBusy,!db.analyzing else{return}
   let key=ShelfRanking(db)
   guard key != shelfKey else{return}
   shelfKey=key;picks=[];shelfTask?.cancel()
   guard !key.papers.isEmpty else{shelfTask=nil;return}
   shelfTask=Task{[weak self] in
    try? await Task.sleep(for:.milliseconds(250))
    guard !Task.isCancelled else{return}
    let rows=await Task.detached(priority:.utility){key.ranked()}.value
    guard let self,!Task.isCancelled,self.shelfKey==key else{return}
    self.picks=rows;self.shelfTask=nil;self.publish()
   }
  }
  var ready=false;var last="";var capture:DispatchWorkItem?
  init(db:LibraryStore,action:@escaping(String,String)->Void){self.db=db;self.action=action}
  func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){if ProcessInfo.processInfo.environment["PAPERAID_SCREENSHOT_DIR"] != nil{webView.window?.setContentSize(NSSize(width:1200,height:778))};ready=true;last="";publish()}
  func publish(){
   guard ready,let view else{return}
   let enc=JSONEncoder()
   if localEnglish != db.language.english {
    localResults.removeAll()
    localEnglish = db.language.english
   }
   var display=db.state
   let shortIDs=Set(display.cards.flatMap(\.sources))
   let longIDs=Set(display.durable.filter{$0.status=="active"}.flatMap(\.sources))
   let refs=shortIDs.union(display.durable.flatMap(\.sources))
   var visible=[String](),local=[String:String]()
   let pending=Set(display.materials.filter{db.eligibleForAI($0) && $0.assessment==nil}.map(\.id))
   display.materials=display.materials.compactMap{m in
    var copy=m;copy.read=db.onShelf(m)
    let reason=localReason(m)
    let included=copy.read || m.isResearchMaterial || shortIDs.contains(m.id) || longIDs.contains(m.id) || !reason.isEmpty
    if included {visible.append(m.id)}
    if !reason.isEmpty && !m.isResearchMaterial {local[m.id]=reason}
    guard included || refs.contains(m.id) else{return nil}
    if !refs.contains(m.id){copy.original=""}
    return copy
   }
   display.observations=nil;display.runs=[];display.folderAssertions=nil
   display.folders=display.folders?.filter{$0.deselected != true}.map{f in var copy=f;copy.bookmark=nil;return copy}
   var summaries=[[String:Any]]()
   let shown=Set(visible)
   for f in display.folders ?? [] {
    guard let s=db.state.folderScans?.last(where:{$0.sourceID==f.id}) else{continue}
    let ids=Set(s.items.compactMap(\.materialID))
    let active=db.scanningFolderID==f.id
    let stage=(!active && !["complete","cancelled"].contains(s.stage) && !(s.stage=="queued" && db.folderBusy)) ? "paused":s.stage
    let unreadable=s.omitted.filter{$0.key.contains("不可读")}.values.reduce(0,+)
    let failed=s.items.filter{$0.status=="failed"}.map(\.relative)
    let brief:[String:Any]=["sourceID":f.id,"stage":stage,"started":s.started.timeIntervalSince1970,"active":active,"inaccessible":stage=="paused" && !s.detail.isEmpty && !s.detail.contains("检查点"),"examined":s.examined,"total":s.items.count,"cursor":s.cursor,"imported":s.imported,"duplicates":s.duplicates,"failed":s.failed+unreadable,"failedNames":Array(failed.prefix(8)),"omitted":s.omitted,"selected":ids.intersection(shown).count,"pending":ids.intersection(pending).count]
    summaries.append(brief)
   }
   display.folderScans=nil
   let profiles=Dictionary(uniqueKeysWithValues:Set(db.state.runs.map(\.space)).map{($0,db.profileSignature($0))})
   let stale=Set(db.state.runs.filter{$0.profileSignature != profiles[$0.space]}.map(\.id))
   display.chats.removeAll{entry in entry.recommendationRunID.map{stale.contains($0)} ?? false}
   display.cards.sort(by:Card.recent)
   display.chats.removeAll{entry in
    guard entry.role=="assistant",entry.paper==nil else{return false}
    return entry.text.hasPrefix("可用于推荐 ") || (entry.text.hasPrefix("选文参考 ") && entry.text.contains("不参与选文")) || (entry.text.hasPrefix("收到了。") && entry.text.contains("待归类"))
   }
   // Hide the retired import-only response, preserving the original history on disk.
   display.chats.removeAll{$0.role=="assistant" && $0.memoryReview==true && $0.text.contains("还没有足够明确的本人判断")}

   if display.intelligent==true {
    display.chats.removeAll{entry in
     guard let paper=entry.paper else{return false}
     return db.excluded(paper,entry.space) || (paper.semanticStatus != nil && !PaperAPI.recommendable(paper))
    }
   }
   guard let data=try? enc.encode(display),let state=try? JSONSerialization.jsonObject(with:data) else{return}
   refreshShelf()
   var packet:[String:Any]=[
    "english":db.language.english,"shelfPicks":picks,"matching":shelfTask != nil,"usage":DeepSeekMeter.snapshot(),"leadIDs":db.leadingQuestions(db.space).map(\.id),
    "visibleIDs":visible,"selection":picks.compactMap{$0["id"]},"local":local,"scans":summaries,"pending":pending.count,
    "library":state,"space":db.space,"researchSpace":db.researchSpace,"loadFailed":db.loadFailed,"saveFailed":db.saveFailed,
    "busy":!db.acceptingInput,"phase":db.folderBusy ? db.folderPhase:db.phase,"folderBusy":db.folderBusy,"analyzing":db.analyzing,
    "analysisFailure":db.analysisFailure,"searchFailure":db.searchFailure,"retrySearch":db.searchRetry != nil,
    "notice":db.notice,"routingCount":db.routingCount,"retryLink":db.lastLinkFailure != nil,"accepted":db.acceptedMessageID
   ]
   packet["overview"]=db.overviewText()
   packet["overviewBusy"]=db.overviewBusy
   packet["overviewError"]=db.overviewError
   packet["synthesized"]=db.state.overviewKey==db.overviewSignature() && db.state.overview != nil
   if var run=db.currentRun,let pick=run.pick,(!stale.contains(run.id) || db.isRead(pick,run.space)) {
    packet["destination"]=db.suggestDestination(run,pick)
    packet["onShelf"]=db.isRead(pick,run.space)
    packet["declined"]=(db.state.deferredPapers?[canonical(pick.id)] ?? .distantPast)>Date().addingTimeInterval(-7*86400)
    packet["noteVersion"]=ReaderNote.version
    packet["noteStatus"]=db.noteStatus
    packet["writingNote"]=db.noteTask != nil
    packet["canExplain"]=db.hasChatKey
    packet["hasEvidence"] = !ReaderNote.sources(pick).isEmpty
    run.papers=[pick];run.warning=""
    if let d=try? enc.encode(run),let r=try? JSONSerialization.jsonObject(with:d){packet["run"]=r;packet["pickID"]=pick.id}
   }
   guard let jsonData=try? JSONSerialization.data(withJSONObject:packet,options:[.sortedKeys]),let json=String(data:jsonData,encoding:.utf8),json != last else{return}
   last=json
   view.evaluateJavaScript("window.receiveNative(\(json))"){[weak self]_,error in if error==nil{self?.scheduleCapture()}}
  }
  func scheduleCapture(){
   guard let path=ProcessInfo.processInfo.environment["PAPERAID_SCREENSHOT_DIR"] else{return}
   capture?.cancel();let work=DispatchWorkItem{[weak self] in
    guard let self,let v=self.view else{return}
    let cfg=WKSnapshotConfiguration();cfg.rect=v.bounds;cfg.snapshotWidth=NSNumber(value:1200 / (v.window?.backingScaleFactor ?? 2))
    let label=self.db.busy ? "busy" : self.db.currentRun != nil ? "recommendations" : self.db.state.chats.filter{$0.space==self.db.space}.isEmpty ? "empty":"message"
    v.takeSnapshot(with:cfg){img,error in
     guard let img,let tiff=img.tiffRepresentation,let rep=NSBitmapImageRep(data:tiff),let png=rep.representation(using:.png,properties:[:]) else{return}
     let folder=URL(fileURLWithPath:path);try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
     try? png.write(to:folder.appendingPathComponent("app-"+label+".png"),options:.atomic)
    }
   };capture=work;DispatchQueue.main.asyncAfter(deadline:.now()+1,execute:work)
  }
  func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage){
   guard message.frameInfo.isMainFrame,let value=message.body as? [String:Any],let cmd=value["action"] as? String else{return}
   let id=value["id"] as? String ?? "",text=value["text"] as? String ?? ""
   if cmd=="ready" {ready=true;publish();return}
   if cmd=="revealLibrary" {NSWorkspace.shared.open(db.root);return}
   if cmd=="retrySave",!db.loadFailed {db.save();db.notice=db.saveFailed ? "":L("本次更改已保存。","Changes saved.");publish();return}
   let requestID=value["requestID"] as? String ?? ""
   guard !db.loadFailed,!db.saveFailed else{publish();releaseRequest(requestID);return}
   if ["send","discover","expand","contrast","explain","retrySearch","retryAnalysis","retryLink","downloadPaper","declinePaper","feedback","saveWeight","space","deactivate"].contains(cmd),!db.acceptingInput {
    releaseRequest(requestID);return
   }
   switch cmd {
   case "send":
    guard !clean(text).isEmpty else{releaseRequest(requestID);return}
    db.pendingMessageID=id
    runInteraction(requestID,L("正在看你的问题","Reading your question")){
     await self.db.converse(text)
     if self.db.notice==LibraryStore.chatKeyMessage {self.action("settings","")}
    }
   case "retryAnalysis":runInteraction(requestID,L("正在重新归类","Reviewing files")){await self.db.analyzeLibrary()}
   case "retryLink":if let link=db.lastLinkFailure {runInteraction(requestID,L("正在核对论文题目","Checking the paper title")){await self.db.resolveLink(link)}}else{releaseRequest(requestID)}
   case "retrySearch":
    if let r=db.searchRetry {runInteraction(requestID,L("正在重新查找论文","Searching again")){await self.db.search(query:r.query,intent:r.intent,required:r.required,alpha:r.alpha,extras:r.extras,workspace:r.space,expanding:r.expanding)}}else{releaseRequest(requestID)}
   case "whyPaper":
    guard db.currentRun?.id==value["runID"] as? String,db.currentRun?.pick?.id==id else{return}
    guard db.hasChatKey else{action("settings","");return}
    db.refreshPick()
   case "explain","contrast":
    guard !db.busy,db.currentRun?.pick != nil else{releaseRequest(requestID);return}
    guard db.hasChatKey else{db.notice=LibraryStore.chatKeyMessage;releaseRequest(requestID);publish();action("settings","");return}
    let prompt=cmd=="explain" ? L("用一个具体例子解释这篇的核心机制，比较它与常规方法的区别。","Use a concrete example to explain how this paper’s approach works and how it differs from the usual method."):L("结合能核对的文件夹论文，解释这篇的新增贡献和仍未解决的问题。资料不足时直接说明。","Compare this paper with verifiable papers from my folders. What does it add and what remains open? Say if the evidence is insufficient.")
    runInteraction(requestID,L("正在核对原文","Checking the source")){await self.db.converse(prompt)}
   case "discover":runInteraction(requestID,L("正在找论文","Looking for papers")){await self.db.findAnother()}
   case "link":
    let count=db.state.materials.count
    do{if let m=try db.addLink(text){db.receive(m);if db.state.materials.count==count {db.notice=L("这个链接已保存，没有重复添加。","That link is already saved.")}}}
    catch{db.notice=L("链接没能保存。请用完整的 http 或 https 地址重试。","Could not save this link. Use a complete http or https URL.")}
   case "file":
    if let name=value["name"] as? String,!["",".",".."].contains(name),let encoded=value["base64"] as? String,encoded.count<140000000,let bytes=Data(base64Encoded:encoded){
     do{let folder=db.root.appendingPathComponent("ImportStaging").appendingPathComponent(UUID().uuidString);try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:folder)}
      let url=folder.appendingPathComponent(URL(fileURLWithPath:name).lastPathComponent);try bytes.write(to:url,options:.atomic)
      if let m=try db.importFile(url){db.receive(m);db.scheduleAnalysis()}else{db.notice=L("这份文件已经收过，没有重复添加。","That file is already in your library.")}
     }catch{db.importFailure(error)}
    }
   case "deselectFolder":db.deselectFolder(id)
   case "rescan":db.startFolder(id)
   case "dismissNotice":db.notice=""
   case "resumeFolder":db.startFolder(id,resume:true)
   case "pauseFolder":db.pauseFolder()

   case "space":db.select(id)
   case "overview":db.refreshOverview()
   case "downloadPaper","declinePaper":
    guard let run=db.currentRun,run.id==value["runID"] as? String,let c=run.pick,c.id==id else{releaseRequest(requestID);return}
    if cmd=="declinePaper" {db.deferPaper(c);publish();return}
    guard let folder=value["folderID"] as? String,!folder.isEmpty else{releaseRequest(requestID);return}
    runInteraction(requestID,L("正在核验并保存 PDF","Checking and saving the PDF")){await self.db.downloadPaper(c,runID:run.id,folderID:folder)}
   case "feedback":db.feedback(id)
   case "expand":runInteraction(requestID,L("正在整理相邻问题","Looking for related questions")){await self.db.expandSearch()}
   case "saveWeight":db.saveWeight()
   case "inspectPDF":
    if let paper=db.currentRun?.papers.first(where:{$0.id==id}),let file=paper.cachedFile {
     let url=db.root.appendingPathComponent("PaperCache").appendingPathComponent(file)
     if let number=value["page"] as? Int,number>0,let doc=PDFDocument(url:url),let page=doc.page(at:number-1) {
      let pdf=PDFView(frame:NSRect(x:0,y:0,width:840,height:760))
      let panel=NSWindow(contentRect:pdf.bounds,styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
      panel.title=paper.title+L(" · PDF 第 "," · PDF page ")+String(number)+L(" 页","")
      panel.contentView=pdf;pdf.document=doc;pdf.autoScales=true
      panel.center();panel.makeKeyAndOrderFront(nil);pdf.go(to:page)
     } else {NSWorkspace.shared.open(url)}
    }
   case "proactive":db.state.proactive=value["enabled"] as? Bool ?? false;db.configureProactive()
   case "open":if let c=db.currentRun?.papers.first(where:{$0.id==id}){openURL(c.url)}
   case "deactivate":
    db.currentRun=nil;db.notice=L("已停用这条记忆，原始材料仍然保留。","Memory disabled. Source materials are unchanged.")
    if let i=db.state.durable.firstIndex(where:{$0.id==id && $0.space==db.space}){db.state.durable[i].status="inactive";db.changed(db.space)}else{
    if let card=db.state.cards.first(where:{$0.id==id && $0.space==db.space}),
       let i=db.state.folderAssertions?.firstIndex(where:{$0.id==card.folderAssertionID}){db.state.folderAssertions?[i].status="disabled";if let aid=card.folderAssertionID{db.forgetObservation([aid])}}
    db.state.cards.removeAll{$0.id==id && $0.space==db.space};db.changed(db.space)
   }
   default:action(cmd,id)
   }
   publish()
  }
  func releaseRequest(_ requestID:String) {
   guard !requestID.isEmpty,let encoded=try? JSONEncoder().encode(requestID) else{return}
   let literal=String(decoding:encoded,as:UTF8.self)
   view?.evaluateJavaScript("window.releaseRequest?.(\(literal))",completionHandler:nil)
  }
  func runInteraction(_ requestID:String,_ phase:String,_ operation:@escaping @MainActor () async -> Void) {
   db.interacting=true;db.phase=phase;db.notice="";db.searchFailure="";db.searchRetry=nil
   publish()
   Task {
    await operation()
    db.interacting=false;db.pendingMessageID=""
    if !db.busy && !db.analyzing {db.phase=""}
    publish()
    releaseRequest(requestID)
   }
  }
  func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
   guard let url=navigationAction.request.url else{decisionHandler(.cancel);return}
   let startPage=url.isFileURL && url.lastPathComponent=="index.html"
   if startPage && (webView.url==nil || webView.url?.standardizedFileURL.path==url.standardizedFileURL.path) {decisionHandler(.allow);return}
   if navigationAction.navigationType == .linkActivated {openURL(url.absoluteString)}
   decisionHandler(.cancel)
  }
 }
}

@MainActor func presentFolderPicker(_ db:LibraryStore){
 let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=true;panel.title=L("选文件夹","Choose research folders");panel.prompt=L("开始整理","Scan")
 panel.message=db.state.modelPermission ? L("只扫描所选目录，不改动源文件。已启用 DeepSeek，允许分析的资料会发送文件名和正文片段。","Only selected folders are scanned. Your files stay in place. DeepSeek receives file names and excerpts you allow.") : L("只扫描所选目录，原文件留在原处。不会把整目录当成你的笔记。","Only selected folders are scanned. Files stay in place. Folder contents are not assumed to be your own notes.")
 panel.begin{result in guard result == .OK else{return};db.selectFoldersAndStart(panel.urls)}
}
struct FolderDiagnosticsView:View {
 @EnvironmentObject var db:LibraryStore
 var body:some View{ScrollView{VStack(alignment:.leading,spacing:10){ForEach((db.state.folderScans ?? []).reversed()){scan in
  VStack(alignment:.leading,spacing:3){Text(db.state.folders?.first{$0.id==scan.sourceID}?.name ?? "资料夹").bold();Text("\(scan.stage) · 元数据 \(scan.examined) · 已处理 \(scan.cursor)/\(scan.items.count) · 原件 \(scan.imported) · 重复 \(scan.duplicates) · 失败 \(scan.failed)");Text(scan.omitted.sorted{$0.key<$1.key}.map{"\($0.key)：\($0.value)"}.joined(separator:"，"));if !scan.detail.isEmpty{Text(scan.detail)};ForEach(scan.items.filter{$0.status=="failed"}){item in Text(item.relative+"："+item.detail)}
  }.font(.caption).textSelection(.enabled)
 }}}}
}

// A read-only shelf projection. Its eight-item limit is never applied to search or to stored memory.
struct ShelfRanking:Equatable,Sendable {
 let english = AppLanguage.current.english
 struct Question:Equatable,Sendable {
  var topic:String,body:String,kind:String
  var sources:[String]
  var lead:Bool
 }
 struct Paper:Equatable,Sendable {
  var id:String,title:String,detail:String,work:String,digest:String
  var notes:[String]
  var read:Bool
 }
 let questions:[Question]
 let papers:[Paper]
 @MainActor init(_ db:LibraryStore) {
  let s=db.space
  let lead=Set(db.leadingQuestions(s).map(\.id))
  var q=[Question]()
  for c in db.orderedJudgments(s) {
   q.append(Question(topic:c.topic,body:String(c.body.prefix(260)),kind:L("近期问题","Recent question"),sources:c.sources,lead:lead.contains(c.id)))
  }
  for c in db.state.durable.filter({$0.space==s && $0.status=="active"}).sorted(by:{$0.updated>$1.updated}) {
   q.append(Question(topic:c.topic,body:String(c.body.prefix(260)),kind:L("长期方向","Long-term interest"),sources:c.sources,lead:false))
  }
  questions=q
  var p=[Paper]()
  for m in db.state.materials where m.space==s && m.downloadedResearchPaper {
   let desc=[m.assessment?.use ?? "",m.assessment?.anchor ?? "",String(m.original.prefix(650))].joined(separator:" ")
   p.append(Paper(id:m.id,title:m.title,detail:String(desc.prefix(1200)),work:canonical(m.work ?? ""),digest:m.sourceDigest ?? "",notes:m.reading?.notes ?? [],read:m.read))
  }
  papers=p
 }
 func ranked() -> [[String:String]] {
  guard !papers.isEmpty else{return []}
  let texts=questions.map{"query: "+$0.topic+" "+$0.body}+papers.map{"passage: "+$0.title+" "+$0.detail}
  let vectors=questions.isEmpty ? nil : try? E5.encode(texts)
  let terms=vectors==nil ? texts.map{Set(tokens($0))}:[]
  var results=[(Double,Paper,[String:String])]()
  for (n,p) in papers.enumerated() {
   let j=n+questions.count
   var best = -Double.infinity,why=[String:String]()
   for (i,q) in questions.enumerated(){
    let direct=q.sources.contains(p.id)
    let linked=direct || q.sources.contains(where:p.notes.contains)
    let similarity:Double
    if let v=vectors {
     similarity=zip(v[i],v[j]).reduce(0.0){$0+$1.0*$1.1}
    } else {
     similarity=Double(terms[i].intersection(terms[j]).count)/sqrt(Double(max(1,terms[i].count*terms[j].count)))
     if similarity==0 && !linked {continue}
    }
    let score=similarity+(linked ? 0.035:0)+(q.lead ? 0.025:0)
    if score>best {
     best=score
     why=["kind":q.kind,"topic":q.topic,"basis":direct ? L("记忆原文","Memory source"):linked ? L("笔记提及","Mentioned in notes"):L("主题相关","Related topic")]
    }
   }
   if questions.isEmpty {
    best=p.read ? 1:0
    why=["kind":L("方向参考","Related area"),"topic":"","basis":L("同一研究方向","Same research area")]
   }
   guard best.isFinite else{continue}
   why["id"]=p.id
   results.append((best,p,why))
  }
  var seen=Set<String>(),out=[[String:String]]()
  for (_,p,why) in results.sorted(by:{$0.0==$1.0 ? $0.1.id<$1.1.id:$0.0>$1.0}) {
   let keys=Set([p.work,p.digest,titleKey(p.title)].filter{!$0.isEmpty})
   if !seen.isDisjoint(with:keys){continue}
   seen.formUnion(keys);out.append(why)
   if out.count==8{break}
  }
  return out
 }
}

@MainActor extension LibraryStore {
 func importDocuments(_ urls:[URL]) async {
  var added=[Material](),duplicates=0,failed=0
  let originals=root.appendingPathComponent("Originals")
  for (i,url) in urls.enumerated() {
   notice=L("正在读取文件 \(i+1) / \(urls.count)","Reading file \(i+1) of \(urls.count)")
   let known=knownFileDigests
   do {
    let prepared=try await Task.detached(priority:.userInitiated){try MaterialLoader.prepare(url,originals:originals,known:known)}.value
    if case .ready(let file)=prepared,let m=commitPrepared(file) {
     added.append(m)
     if let n=state.materials.firstIndex(where:{$0.id==m.id}){
      state.materials[n].sourceModified=(try? url.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate
     }
    } else {duplicates+=1}
   } catch {failed+=1}
  }
  save();receiveBatch(added,duplicates:duplicates,failures:failed)
  if !added.isEmpty {scheduleAnalysis()}
 }
}
