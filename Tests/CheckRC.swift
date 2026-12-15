import AppKit
import WebKit
@main struct Probe {
 @MainActor static func main() async throws {
  UserDefaults.standard.set("zh", forKey: AppLanguage.key)
    setbuf(stdout,nil);_=NSApplication.shared
  let root=URL(fileURLWithPath:CommandLine.arguments[1]), dir=URL(fileURLWithPath:CommandLine.arguments[2])
  precondition(URLProtocol.registerClass(Mock.self))
  let db=LibraryStore(root:root)
  precondition(db.isolated && !db.hasChatKey)
  await db.converse("这是一条测试")
  precondition(Mock.count==0 && db.state.chats.isEmpty && db.state.runs.isEmpty)
  db.notice=""
  var settingsCount=0
  db.state.proactive=false;db.state.intelligent=true
  let c=PrototypeWeb.Coordinator(db:db,action:{a,_ in if a=="settings"{settingsCount+=1};print("action",a)})
  let cfg=WKWebViewConfiguration();cfg.websiteDataStore = .nonPersistent()
  cfg.userContentController.add(c,name:"native")
  let web=WKWebView(frame:NSRect(x:0,y:0,width:850,height:620),configuration:cfg)
  web.navigationDelegate=c;c.view=web
  web.loadFileURL(dir.appendingPathComponent("index.html"),allowingReadAccessTo:dir)
  for _ in 0..<100 where !c.ready {try await Task.sleep(for:.milliseconds(100))}
  func test(_ label:String,_ expr:String) async throws {
   c.publish()
   try await Task.sleep(for:.milliseconds(160))
   let js = """
   (()=>{const q=s=>document.querySelector(s),all=s=>Array.from(document.querySelectorAll(s)),a=k=>q('[data-action="'+k+'"]'), go=k=>q('nav [data-page="'+k+'"]').click(),f=s=>getComputedStyle(q(s)).fontSize,b=s=>{let r=q(s).getBoundingClientRect();return [Math.round(r.top),Math.round(r.bottom)]},type=t=>{q('#draft').value=t;q('#draft').dispatchEvent(new Event('input',{bubbles:true}))}; \(expr)})()
   """
   do { print(label,try await web.evaluateJavaScript(js) ?? "-") } catch {print(label,error as NSError,(error as NSError).userInfo);throw error}
  }
  let sizes=[(850,620),(1200,750),(1440,900)]
  let dims="""
   return JSON.stringify({size:[innerWidth,innerHeight],page:[document.body.scrollWidth,document.body.scrollHeight],hero:q('.hero h1').innerText,fonts:['.hero h1','nav button','#draft','#send','#discover','.rec-foot','.bubble' in window?'.bubble':'.hero p'].map(f),buttons:['.quick','#discover','#conversation','#draft','#send','.rec-foot'].map(b),conversation:q('#conversation').clientHeight,starter:q('.starter')?.innerText,status:q('#phase').innerText});
  """
  for (x,y) in sizes {web.setFrameSize(NSSize(width:x,height:y));try await test("empty",dims)}
  web.setFrameSize(NSSize(width:850,height:620))
  try await test("start draft","type('API 原文');return true")
  db.language = .en
  precondition(AppLanguage.current == .en && LibraryStore(root:root).language == .en)
  try await test("English UI",#"""
   if(document.documentElement.lang!=='en'||q('#draft').value!=='API 原文')throw Error('switch lost draft');
   type('');
   for(const page of ['home','shelf','memory','loop','home']){
    go(page);
    if(/[\u4e00-\u9fff]/.test(document.body.innerText)||document.body.scrollWidth>innerWidth)throw Error(page+' '+document.body.innerText);
   }
   a('example').click();
   if(q('#draft').value.trim()!=='Find papers on')throw Error('starter');
   type('A study of retrieval');q('#discover').click();
   if(!q('#modal').open||!q('#modal').innerText.includes('Start search'))throw Error('confirmation');
   q('#modal').close();return document.body.innerText;
   """#)
  for (x,y) in sizes {web.setFrameSize(NSSize(width:x,height:y));try await test("English layout",dims)}
  web.setFrameSize(NSSize(width:850,height:620))
  await db.converse("Why did you recommend this paper?")
  precondition(db.notice.contains("Chat requires") && db.state.chats.isEmpty && Mock.count==0)
  db.language = .zh
  db.notice=""
  try await test("switch back","if(q('#draft').value!=='A study of retrieval'||q('#send').innerText!=='发送')throw Error('draft lost');type('');return true")
  try await test("no-key", "type('保留原草稿');q('#send').click();return q('#draft').value")
  try await Task.sleep(for:.milliseconds(500))
  precondition(settingsCount==1 && db.state.chats.isEmpty && Mock.count==0)
  try await test("draft after settings","if(q('#draft').value!=='保留原草稿')throw Error('draft lost');q('#discover').click();return q('#modal').open")
  try await test("public search remains available without key","const ok=q('#modal').open;q('#modal').close();type('');return ok")
  precondition(settingsCount==1)
  db.state.modelPermission=true
  try await test("configured","return JSON.stringify([q('#draft').value,q('#mode').innerText,q('#send').innerText])")
  precondition(db.hasChatKey)
  for (code,label) in [(401,"密钥无效"),(402,"余额不足"),(200,"受控服务答案")]{
   Mock.code=code
   await db.converse("对照实验怎么设计？")
   precondition(db.state.chats.last?.text.contains(label)==true)
   print("mock chat",code,label)
  }
  precondition(Mock.count==3)
  db.state.modelPermission=false
  db.state.chats=[];db.searchFailure="";db.searchRetry=nil;db.notice=""
  try await test("search empty","q('#discover').click();return q('#draft').value")
  try await test("navigation",#"type('对照实验如何设计？\n分组是否均衡？');go('shelf');go('memory');const m=q('.memory').innerText;a('ask').click();go('loop');const l=q('.journal').innerText;a('ask').click();q('.brand').click();return JSON.stringify([m,l,q('#draft').value]);"#)
  db.state.folders=(0..<6).map{FolderSource(id:String($0),path:root.appendingPathComponent("demo\($0)/实验记录").path,name:"实验记录",owned:false,externalConsent:false)}
  var scans=[FolderScan]()
  for i in 0..<6 {
   var s=FolderScan(sourceID:String(i));s.stage="complete"
   if i==1{s.examined=1;s.omitted=["输出":1]}
   if i==2{s.stage="paused";s.detail="已保存检查点"}
   if i==3{s.duplicates=1}
   if i==4{s.stage="paused";s.detail="无权限"}
   if i==5{s.examined=1;s.failed=1;s.items=[FolderItem(id:"a",relative:"损坏样例.pdf",bytes:10,score:0,status:"failed")]}
   scans.append(s)
  }
  db.state.folderScans=scans
  try await test("folders","a('folders').click();const t=all('.folder-tile').map(x=>[x.querySelector('b').innerText,x.querySelector('.actions').innerText]);const v=[innerHeight,b('#modal'),b('#modal-foot')];a('close').click();return JSON.stringify([v,t]);")
  db.folderBusy=true;db.folderPhase="正在整理样例";db.scanningFolderID="2"
  try await test("busy","type('研究提问'.repeat(140));q('#composer').requestSubmit();return JSON.stringify([q('#hint').innerText,q('#send').disabled,q('#draft').value.length,b('#draft'),b('#phase'),b('#conversation')]);")
  db.folderBusy=false;db.scanningFolderID=nil
  try await test("IME",#"type('继续');q('#draft').dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',isComposing:true,bubbles:true}));return q('#draft').value"#)
  print("IME chat count",db.state.chats.count)
  db.state.modelPermission=true
  try await test("send",#"q('#composer').requestSubmit();q('#composer').requestSubmit();return q('#draft').value"#)
  try await Task.sleep(for:.milliseconds(300))
  try await test("sent","return JSON.stringify([q('#draft').value,q('#conversation').innerText,f('.bubble'),f('#phase')])")
  db.state.modelPermission=false
  let s=db.space
  let papers=["A","B"].map{Candidate(id:$0,title:"样例论文"+$0,authors:"研究小组",year:2025,abstract:"模拟摘要"+$0,url:"https://example.invalid/"+$0,evidence:"样例证据"+$0,locator:"摘要",journalText:"理由"+$0,chatSummary:"案例"+$0,explanationVersion:6)}
  let run=Run(id:"R1",space:s,intent:"比较干预与对照",queries:["demo"],required:"",alpha:0.5,encoder:"local",papers:papers,warning:"",profileSignature:db.profileSignature(s))
  db.state.runs=[run];db.currentRun=run;db.appendJournal(run,paper:papers[0],automatic:false)
  let history=db.state.chats
  try await test("paper follow-up without key","a('explain').click();return q('#draft').value")
  try await Task.sleep(for:.milliseconds(450))
  precondition(settingsCount==2 && db.state.chats.count==history.count && Mock.count==4)
  db.state.modelPermission=true
  await db.converse("这篇论文的方法是什么？")
  precondition(Mock.count==5 && db.state.chats.last?.text=="受控服务答案")
  print("paper followup mock verified")
  db.state.modelPermission=false;db.state.chats=history
  
  db.state.chats.append(Entry(space:s,role:"assistant",text:"样例论文A",paper:papers[0],recommendationRunID:run.id));db.save()
  try await test("paper A","if(a('read'))throw Error('legacy read');return q('.top-paper h3').innerText")
  var next=run;next.papers.removeFirst();db.currentRun=next;db.state.runs=[next];db.appendJournal(next,paper:papers[1],automatic:false)
  try await test("journal after next","const summary=[q('#phase').innerText,q('.top-paper h3').innerText,f('.bubble'),f('.top-paper .meta')];a('journal').click();summary.push(q('.journal').innerText);go('home');return JSON.stringify(summary);")
  print("read",db.state.read.map(\.title),"journal evidence",db.state.journals?.map{$0.sources.first?.title ?? ""} ?? [])
  let anotherPaper=Candidate(id:"B",title:"不同方向的B",authors:"合成",year:2026,abstract:"另一个摘要",url:"https://example.invalid/other-B",evidence:"另一个证据",journalText:"另一个理由",explanationVersion:6)
  let different=Run(id:"R2",space:"other",intent:"其他方向",queries:["other"],required:"",alpha:0.5,encoder:"local",papers:[anotherPaper],warning:"",profileSignature:db.profileSignature("other"))
  db.appendJournal(different,paper:anotherPaper,automatic:false)
  db.appendJournal(run,paper:papers[1],automatic:false)
  db.save()
  precondition(db.state.journals?.count==3)
  try await test("match after newer different direction",#"a('journal').click();const row=q('.journal').innerText,url=q('.journal a')?.href;a('allNotes').click();const count=all('.journal .note-card').length;go('home');return JSON.stringify({row,url,count});"#)
  let restart=LibraryStore(root:root)
  precondition(restart.currentRun?.pick?.id=="B" && restart.state.journals?.count==3)
  print("PASS restart B + 3 stored notes")
  let saved=db.state.journals
  db.state.journals?.removeAll{$0.selection?.paperID=="B" && $0.space==s}
  try await test("missing exact evidence",#"a('journal').click();const text=q('.journal').innerText;go('home');return text"#)
  db.state.journals=saved
  precondition(db.state.read.isEmpty && db.state.journals?.count==3)
  db.state.read=[];db.currentRun=run
  var alternate=run
  alternate.id="R3"
  alternate.papers[0].short=0.9;alternate.papers[0].long=0.1
  alternate.papers[1].short=0.1;alternate.papers[1].long=0.9
  db.currentRun=alternate;db.state.runs.append(alternate)
  db.appendJournal(alternate,paper:alternate.pick,automatic:false)
  db.feedback("too_narrow")
  try await test("rerank B",#"a('journal').click();const out=[q('.journal').innerText,q('.journal a')?.href];go('home');return JSON.stringify(out)"#)
  db.feedback("too_broad")
  try await test("rerank A",#"a('journal').click();const out=[q('.journal').innerText,q('.journal a')?.href];go('home');return JSON.stringify(out)"#)
  db.searchFailure="没能连上论文数据库。请检查网络，再试一次。";db.searchRetry=("demo","比较干预与对照","",0.5,false,s,false)
  try await test("failed search","return JSON.stringify([q('#phase').innerText,q('.top-paper .meta').innerText]);")
  db.searchFailure="";db.searchRetry=nil;db.notice=""
  db.saveFailed=true
  try await test("saveFailed","type('草稿');return JSON.stringify([q('#phase').innerText,q('#send').disabled,q('#hint').innerText])")
  db.saveFailed=false
  try await test("save recovered","return JSON.stringify([q('#draft').value,q('#send').disabled])")
  db.loadFailed=true
  try await test("loadFailed","return JSON.stringify([q('main').innerText,q('#draft')===null])")
  db.language = .en
  try await test("English recovery","if(!q('main').innerText.includes('Show library in Finder'))throw Error('missing recovery');return true")
  exit(0)
 }
}
