import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

@main struct PaperAidApp: App {
    @StateObject private var store=LibraryStore()
    var body: some Scene {
        WindowGroup("Paper-Aid") { PrototypeRoot().environmentObject(store).frame(minWidth:850,minHeight:620) }
        .defaultSize(width:1200,height:750)
        .commands { CommandGroup(replacing:.newItem) {} }
    }
}
struct RootView: View {
    @EnvironmentObject var db:LibraryStore
    @State var page="研究台"
    @State var columns:NavigationSplitViewVisibility = .detailOnly
    @State var sheet=""
    @State var inspect:Material?
    @State var memorySource:Material?
    var body:some View {
        NavigationSplitView(columnVisibility:$columns) {
            VStack(alignment:.leading,spacing:20){
                HStack{Image(systemName:"books.vertical.fill").font(.title).foregroundStyle(.teal);Text("Paper-Aid").font(.title2.bold())}.padding(.top,16)
                Text("私人研究工作台").font(.caption).foregroundStyle(.secondary)
                Divider()
                Text("工作区").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(db.state.spaces){w in
                    Button{db.select(w.id)}label:{HStack{Image(systemName:"folder");Text(w.name);Spacer();if db.space==w.id{Image(systemName:"checkmark.circle.fill")}}.padding(9).background(db.space==w.id ? Color.teal.opacity(0.12):.clear).clipShape(RoundedRectangle(cornerRadius:9))}.buttonStyle(.plain)
                }
                Divider()
                ForEach(["研究台","资料库","记忆","查找记录"],id:\.self){p in Button{page=p}label:{Label(p,systemImage:icon(p)).frame(maxWidth:.infinity,alignment:.leading).padding(9).background(page==p ? Color.secondary.opacity(0.12):.clear).clipShape(RoundedRectangle(cornerRadius:9))}.buttonStyle(.plain)}
                Spacer()
                Label(db.state.modelPermission ? "DeepSeek 已授权" : "本地模式 · 未启用模型",systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary)
                Button{sheet="settings"}label:{Label("设置与能力",systemImage:"gearshape")}
            }.padding(18).navigationSplitViewColumnWidth(240)
        } detail:{
            VStack(spacing:0){
                HStack { Text("Paper-Aid").font(.title2.bold()); Spacer();Picker("工作区",selection:Binding(get:{db.space},set:{db.select($0)})){ForEach(db.state.spaces){w in Text(w.name).tag(w.id)}}.labelsHidden().frame(width:210);Menu {Button("资料库"){page="资料库"};Button("研究记忆"){page="记忆"};Button("探索记录"){page="查找记录"};Button("返回聊天"){page="研究台"};Divider();Button("高级设置"){sheet="settings"};Button("推荐诊断面板"){page="高级"}}label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).fixedSize()}.padding(20)
                Divider()
                if !db.state.onboarding && page != "研究台" {
                    HStack{Image(systemName:"info.circle");Text("导入资料后，AI 会根据内容整理研究方向。");Spacer();Button("知道了"){db.state.onboarding=true;db.save()}}.font(.callout).padding().background(.teal.opacity(0.08))
                }
                Group {
                    switch page {
                    case "资料库": LibraryView(open:{$0.kind=="link" ? openURL($0.source) : (inspect=$0)},remember:{memorySource=$0})
                    case "记忆": MemoryView(open:{id in inspect=db.state.materials.first{$0.id==id}},add:{presentFolderPicker(db)})
                    case "查找记录": HistoryView()
                    case "高级": ResearchView()
                    default: ChatHome()
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                Divider()
                HStack{if db.busy{ProgressView().controlSize(.small)};Text(db.busy ? db.phase : db.status).font(.caption).lineLimit(2);Spacer()}.padding(10).background(.bar)
            }
        }
        .sheet(isPresented:Binding(get:{!sheet.isEmpty},set:{if !$0{sheet=""}})){EditorSheet(kind:sheet).environmentObject(db)}
        .sheet(item:$inspect){m in MaterialView(material:m).environmentObject(db)}
        .sheet(item:$memorySource){m in MemoryEditor(material:m).environmentObject(db)}
        .onAppear{db.configureProactive()}
        .onDrop(of:[.fileURL],isTargeted:nil){providers in
            for p in providers { _=p.loadObject(ofClass:URL.self){u,_ in if let u { Task{@MainActor in do{try db.importFile(u)}catch{db.status=error.localizedDescription}} }} };return true
        }
    }
    func icon(_ p:String)->String{["研究台":"bubble.left.and.text.bubble.right","资料库":"books.vertical","记忆":"brain","查找记录":"clock.arrow.circlepath"][p] ?? "circle"}

}
func openURL(_ raw:String){if let u=URL(string:raw),["http","https"].contains(u.scheme ?? ""){NSWorkspace.shared.open(u)}}
struct ResearchView:View {
    @EnvironmentObject var db:LibraryStore
    @State var query=""
    @State var intent=""
    @State var required=""
    @State var alpha=0.85
    @State var extra=false
    @State var message=""
    @State var all=false
    var body:some View {
        HSplitView {
            VStack(alignment:.leading,spacing:14){
                Text("统一聊天").font(.headline)
                ScrollViewReader {proxy in ScrollView{LazyVStack(alignment:.leading,spacing:14){
                    if db.state.chats.filter({$0.space==db.space}).isEmpty{VStack(alignment:.leading,spacing:12){Image(systemName:"sparkle.magnifyingglass").font(.largeTitle).foregroundStyle(.teal);Text("把问题和材料放在一起").font(.title3.bold());Text("拖入 PDF、Word 或 Markdown。论文不会自动变成你的观点；在资料库中选中本人原话，才能写入工作区记忆。\n\n右侧查找会访问 OpenAlex，只发送你填写的公开主题词。无 Key 也能使用。") .foregroundStyle(.secondary)}.padding(20)}
                    ForEach(db.state.chats.filter{$0.space==db.space}){e in VStack(alignment:.leading,spacing:6){Text(e.role=="user" ? "你" : "Paper-Aid").font(.caption.bold()).foregroundStyle(e.role=="user" ? .teal : .secondary);Text(e.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.padding(13).background(e.role=="user" ? Color.teal.opacity(0.08):Color.secondary.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius:12)).id(e.id)}
                }}.onChange(of:db.state.chats.count){_,_ in if let id=db.state.chats.last?.id{proxy.scrollTo(id,anchor:.bottom)}}}
                Text(db.state.modelPermission ? "DeepSeek 会结合允许分析的资料和对话。" : "问答需要在设置中填写 DeepSeek API Key。").font(.caption).foregroundStyle(.secondary)
                HStack(alignment:.bottom){TextField("说说你的研究问题…",text:$message,axis:.vertical).lineLimit(2...5).textFieldStyle(.roundedBorder);Button{let m=message;message="";Task{await db.converse(m)}}label:{Image(systemName:"arrow.up")}.buttonStyle(.borderedProminent).tint(.teal).disabled(clean(message).isEmpty || db.busy)}
            }.padding(20).frame(minWidth:300,idealWidth:390)
            ScrollView{VStack(alignment:.leading,spacing:16){
                HStack{Text("找下一篇值得读的论文").font(.title3.bold());Spacer();Image(systemName:"network").foregroundStyle(.teal)}
                TextField("公开研究主题词",text:$query).textFieldStyle(.roundedBorder)
                TextField("本轮研究问题（启用 DeepSeek 后用于分析和讲解）",text:$intent,axis:.vertical).lineLimit(1...3).textFieldStyle(.roundedBorder)
                TextField("必须满足的实验/方法条件（无证据则未知）",text:$required,axis:.vertical).lineLimit(1...3).textFieldStyle(.roundedBorder)
                HStack{Text("短期 \(Int(alpha*100))% / 长期 \(Int((1-alpha)*100))%").font(.caption.monospacedDigit());Spacer();Button("只看当前"){alpha=1};Button("拓宽"){alpha=0.6}}
                Slider(value:$alpha,in:0...1,step:0.05).tint(.teal)
                HStack{Button("保存为工作区权重"){db.state.weights[db.space]=alpha;db.save();db.status="已明确保存当前工作区权重。"};Toggle("附加预设公开主题（最多 3 路）",isOn:$extra).font(.caption)}
                Button{Task{await db.search(query:query,intent:intent,required:required,alpha:alpha,extras:extra)}}label:{Label(db.busy ? db.phase : "真实查找 · 最多 20 篇候选",systemImage:"magnifyingglass").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).tint(.teal).disabled(db.busy || clean(query).isEmpty)
                if let run=db.currentRun {
                    Divider()
                    Text(run.warning).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    HStack{Text(run.required.isEmpty ? "本轮推荐" : "已核验匹配 \(run.papers.filter{$0.gate.hasPrefix("pass")}.count) 篇").font(.headline);Spacer();Toggle("看全部 \(run.papers.count)",isOn:$all).toggleStyle(.checkbox).font(.caption)}
                    if !run.required.isEmpty{Text("硬条件：\(run.required)\nunknown 候选不算精确匹配；可查看固定原文，用页码与原句人工核验全部条件。").font(.caption).foregroundStyle(.orange)}
                    if !run.required.isEmpty {
                        ForEach(Array(run.papers.filter{$0.gate.hasPrefix("pass")}.prefix(3))){c in CandidateView(c:c,alpha:run.alpha)}
                        Text("待核验 / 未满足候选").font(.caption.bold()).foregroundStyle(.secondary)
                    }
                    ForEach(Array(run.papers.filter{run.required.isEmpty || !$0.gate.hasPrefix("pass")}.prefix(all ? 20 : 3))){c in CandidateView(c:c,alpha:run.alpha)}
                    HStack{Menu("反馈 / 本轮重排") {Button("太泛 · 明确增加短期权重 0.10"){db.feedback("too_broad")};Button("太窄 · 明确增加长期权重 0.10"){db.feedback("too_narrow")};Button("证据不足 · 保留排序并记录"){db.say("本轮反馈：证据不足；没有改变权重。请在原文核验，候选不算满足硬条件。")};Button("候选里没有 · 再填写新查询"){query="";db.say("本轮反馈：缺少候选。请填写补充公开主题词重新检索；未改变长短期权重。")}};Spacer();Text("α = \(run.alpha,specifier:"%.2f")").font(.caption.monospacedDigit())}
                } else {Text("先用公开索引收集候选，再排除已读、去重，分别计算短期与长期相关分。原文无法取得时明确标为摘要或题录。").foregroundStyle(.secondary).padding(.vertical,22)}
            }.padding(22)}.frame(minWidth:460,idealWidth:580)
        }.onChange(of:db.space){_,_ in alpha=db.state.weights[db.space] ?? 0.85}.onAppear{alpha=db.state.weights[db.space] ?? 0.85}
    }
}
struct CandidateView:View {
    @EnvironmentObject var db:LibraryStore
    let c:Candidate;let alpha:Double
    @State var verify=false
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            Text(c.title).font(.headline).textSelection(.enabled)
            Text("\(c.authors) · \(c.year==0 ? "年份未知":String(c.year))").font(.caption).foregroundStyle(.secondary)
            HStack{Text(c.coverage).padding(4).background(.teal.opacity(0.1)).clipShape(Capsule());Text(c.gate).foregroundStyle(c.gate.hasPrefix("unknown") ? .orange:.secondary)}.font(.caption)
            Text("S \(score(c.short))    L \(score(c.long))    综合 \(String(format:"%.3f",c.score))").font(.caption.monospaced()).foregroundStyle(.teal)
            Text(c.reason).font(.caption).foregroundStyle(.secondary)
            if let semantic=c.semanticStatus{Text(semantic).font(.caption).foregroundStyle(.secondary)}
            if !c.evidence.isEmpty{DisclosureGroup("原文依据 · \(c.locator)"){Text(c.evidence).font(.callout).textSelection(.enabled);if let r=c.revision{Text("PDF SHA256 前缀：\(r)").font(.caption.monospaced())}}}
            HStack{Button("来源 / 原文"){openURL(c.url)};if let pdf=c.pdf{Button("PDF"){openURL(pdf)}};if let file=c.cachedFile{Button("本轮固定版"){NSWorkspace.shared.open(db.root.appendingPathComponent("PaperCache").appendingPathComponent(file))}};if let r=db.currentRun,!r.required.isEmpty,c.cachedFile != nil{Button("核验硬条件"){verify=true}}}.font(.caption)
        }.padding(16).background(Color(nsColor:.controlBackgroundColor)).clipShape(RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).stroke(Color.secondary.opacity(0.13))).sheet(isPresented:$verify){GateEditor(candidate:c).environmentObject(db)}
    }
    func score(_ n:Double?)->String{n.map{String(format:"%.3f",$0)} ?? "缺画像"}
}
struct LibraryView:View {
    @EnvironmentObject var db:LibraryStore
    var open:(Material)->Void;var remember:(Material)->Void
    @State var filter=""
    var body:some View {
        VStack(alignment:.leading,spacing:18){HStack{Text("资料库").font(.title2.bold());Spacer();TextField("筛选标题",text:$filter).frame(width:230).textFieldStyle(.roundedBorder)}
            ScrollView{LazyVStack(spacing:12){
                let ms=db.state.materials.filter{$0.space==db.space && (filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter))}
                if ms.isEmpty{ContentUnavailableView("还没有材料",systemImage:"tray.and.arrow.down",description:Text("拖入 PDF / Word / Markdown，或放一份笔记、存一个链接。"))}
                ForEach(ms.reversed()){m in VStack(alignment:.leading,spacing:9){HStack{Image(systemName:m.kind=="paper" ? "doc.richtext":m.kind=="link" ? "link":"note.text").foregroundStyle(.teal);Text(m.title).font(.headline);Spacer();Text(m.kind.uppercased()).font(.caption).foregroundStyle(.secondary)};Text("\(m.added.formatted()) · \(m.locator ?? "原文保存于本机")").font(.caption).foregroundStyle(.secondary);HStack{Button("打开 / 查看原文"){open(m)};if m.kind != "link"{Button("从本人原话添加记忆"){remember(m)}};Spacer();if db.onShelf(m){Text("已在文件夹中")}}}.padding(15).background(Color.secondary.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius:12))}
            }}
        }.padding(24)
    }
}
struct MemoryView:View {
    @EnvironmentObject var db:LibraryStore
    var open:(String)->Void;var add:()->Void
    var body:some View {
        ScrollView{VStack(alignment:.leading,spacing:18){HStack{Text("工作区记忆").font(.title2.bold());Spacer();Button("选文件夹",action:add)};Text("只有你确认作者与适用方向的原话才能生效。短期最多 12 卡；同主题修改保留创建时间。长期必须由你明确设为持续方向。").foregroundStyle(.secondary)
            Text("短期 · 当前任务与卡点").font(.headline)
            let cards=db.state.cards.filter{$0.space==db.space}
            if cards.isEmpty{Text("暂无短期卡片。请在资料库选择材料 → 从本人原话添加记忆。").foregroundStyle(.secondary)}
            ForEach(cards){c in block(topic:c.topic,body:c.body,use:c.use,sources:c.sources){db.state.cards.removeAll{$0.id==c.id};db.changed(db.space)}}
            Divider();Text("长期 · 明确持续方向").font(.headline)
            let entries=db.state.durable.filter{$0.space==db.space && $0.status=="active"}
            if entries.isEmpty{Text("暂无生效的长期方向。论文上传和导读不会自动计为个人偏好。").foregroundStyle(.secondary)}
            ForEach(entries){c in block(topic:c.topic,body:c.body,use:c.use,sources:c.sources){if let i=db.state.durable.firstIndex(where:{$0.id==c.id}){db.state.durable[i].status="inactive";db.changed(db.space)}}}
        }.padding(24)}
    }
    func block(topic:String,body:String,use:String,sources:[String],remove:@escaping()->Void)->some View{VStack(alignment:.leading,spacing:10){Text(topic).font(.headline);Text(body).textSelection(.enabled);if !use.isEmpty{Text("推荐用途："+use).font(.callout).foregroundStyle(.secondary)};HStack{ForEach(sources,id:\.self){id in Button("查看原话出处"){open(id)}};Spacer();Button("停用",action:remove)}}.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(.teal.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius:12))}
}
struct HistoryView:View {
    @EnvironmentObject var db:LibraryStore
    var body:some View{ScrollView{VStack(alignment:.leading,spacing:15){Text("查找记录与已读").font(.title2.bold());ForEach(db.state.runs.filter{$0.space==db.space}.reversed()){r in VStack(alignment:.leading,spacing:8){Text(r.queries.joined(separator:" · ")).font(.headline);Text("\(r.date.formatted()) · α \(r.alpha,specifier:"%.2f") · \(r.papers.count) 候选").font(.caption);Text(r.warning).font(.caption).foregroundStyle(.secondary);Button("恢复这轮候选"){var x=r;x.warning="历史快照：以下排序基于当时记忆，不代表当前画像。\n"+x.warning;x.papers.removeAll{db.isRead($0,r.space)};db.currentRun=x;db.status="候选已恢复，请返回研究台查看。"}}.padding().background(Color.secondary.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius:12))};Divider();Text("已选文件夹中的论文").font(.headline);ForEach(db.state.materials.filter{db.onShelf($0)}){m in Text(m.title)}}.padding(24)}}
}
struct EditorSheet:View {
    @EnvironmentObject var db:LibraryStore
    @Environment(\.dismiss) var dismiss
    let kind:String
    @State var title=""
    @State var bodyText=""
    @State var secret=""
    @State var own=false
    @State var analysisConsent=false
    @State var error=""
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{Text(kind=="settings" ? L("设置","Settings") : kind=="link" ? L("放一个论文链接","Add a paper link"):L("存链接","Save link")).font(.title2.bold());Spacer();Button(L("关闭","Close")){dismiss()}.keyboardShortcut(.cancelAction)}
            if kind=="settings" {
                Picker(L("语言 / Language","Language / 语言"), selection: $db.language) {
                    Text(L("跟随系统","System default")).tag(AppLanguage.system)
                    Text("简体中文").tag(AppLanguage.zh)
                    Text("English").tag(AppLanguage.en)
                }
                Text(L("新回答和推荐解释会使用所选语言，原文和历史记录保持不变。","New replies and explanations use this language. Your sources and chat history stay as written."))
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                Text("DeepSeek").font(.headline)
            }
            if kind=="settings",db.isolated {
                Text(L("当前使用独立资料库。不会读取或修改系统钥匙串。","This library is isolated. Paper-Aid won’t read or change your Keychain."))
            } else if kind=="settings" {
                SecureField(db.state.modelPermission ? L("输入新的 API Key","Enter a replacement API key") : L("粘贴 API Key","Paste your API key"),text:$secret)
                    .textFieldStyle(.roundedBorder).onSubmit{saveSecret()}
                Text(L("密钥保存在系统钥匙串。启用后，DeepSeek 可接收允许分析的文件名与内容片段、研究记忆和相关对话，用于归类、研究记忆、讨论和选文讲解。保存不代表连接已验证。","Your key is stored in macOS Keychain. DeepSeek may receive file names and excerpts you allow, research memories and relevant chats for classification, discussion and paper explanations. Saving the key does not test the connection.")).font(.caption).foregroundStyle(.secondary)
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
                HStack {
                    if db.state.modelPermission {
                        Button(L("移除密钥","Remove key"),role:.destructive) {
                            do {try writeKeychain("");db.setModelPermission(false);secret="";dismiss()}
                            catch {self.error=L("未能移除密钥，请检查钥匙串权限。","Could not remove the key. Check Keychain permissions.")}
                        }
                    }
                    Spacer()
                    Button(L("保存","Save")){saveSecret()}.buttonStyle(.borderedProminent).tint(.teal).disabled(clean(secret).isEmpty)
                }
            } else if kind=="link" {
                TextField("https://doi.org/...",text:$title).textFieldStyle(.roundedBorder)
                if !error.isEmpty{Text(error).foregroundStyle(.red)}
                Button(L("保存","Save")){do{if let m=try db.addLink(title){db.receive(m)};dismiss()}catch{self.error=L("这个链接还不完整。检查一下地址，再试一次。","Enter a complete URL and try again.")}}.buttonStyle(.borderedProminent).tint(.teal)
            }

        }.padding(26).frame(width:kind=="settings" ? 450:620)
    }
    private func saveSecret(){
        let value=secret.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty else{return}
        do {
            try writeKeychain(value)
            secret=""
            db.setModelPermission(true)
            db.notice=L("已保存 DeepSeek 密钥","DeepSeek key saved")
            dismiss()
        } catch {self.error=L("未能保存，请检查钥匙串权限。","Could not save the key. Check Keychain permissions.")}
    }
}
struct MemoryEditor:View {
    @EnvironmentObject var db:LibraryStore
    @Environment(\.dismiss) var dismiss
    let material:Material
    @State var topic=""
    @State var quote=""
    @State var use=""
    @State var long=false
    @State var confirmed=false
    @State var error=""
    var body:some View{VStack(alignment:.leading,spacing:14){HStack{Text(L("从原话写入记忆","Add a memory from a quote")).font(.title2.bold());Spacer();Button(L("取消","Cancel")){dismiss()}};Text(material.title).font(.headline);ScrollView{Text(material.original).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:150).padding(10).background(Color.secondary.opacity(0.05));TextField(L("主题（同主题会更新现有卡片）","Topic (an existing topic will be updated)"),text:$topic).textFieldStyle(.roundedBorder);TextField(L("粘贴上方一段本人原话（精确匹配）","Paste your exact words from the text above"),text:$quote,axis:.vertical).lineLimit(2...5).textFieldStyle(.roundedBorder);TextField(L("这条记忆怎样用于推荐？","How should this guide recommendations?"),text:$use).textFieldStyle(.roundedBorder);Toggle(L("我明确将此设为持续的长期方向","Keep this as a long-term research interest"),isOn:$long);Toggle(L("确认这段判断由我撰写；不是论文原文或导读","I wrote this passage and it expresses my own judgment."),isOn:$confirmed);Text(L("来源保留材料 ID 与固定原文；未经确认的内容不会提升成画像。","The original quote and source ID will be retained. Only confirmed statements shape your profile.")).font(.caption).foregroundStyle(.secondary);if !error.isEmpty{Text(error).foregroundStyle(.red)};Button(L("确认写入","Save memory")) {do{try db.memory(material:material,topic:topic,body:quote,use:use,long:long,confirmed:confirmed);dismiss()}catch{self.error=error.localizedDescription}}.buttonStyle(.borderedProminent).tint(.teal).disabled(!confirmed || clean(quote).isEmpty || clean(topic).isEmpty)}.padding(26).frame(width:650)}
}
struct MaterialView:View {
    @EnvironmentObject var db:LibraryStore
    @Environment(\.dismiss) var dismiss
    let material:Material
    @State var memory=false
    var body:some View{VStack(alignment:.leading,spacing:12){HStack{Text(material.title).font(.headline);Spacer();if let file=material.file{Button(L("用系统打开原件","Open original")){NSWorkspace.shared.open(db.root.appendingPathComponent("Originals").appendingPathComponent(file))}};if material.kind=="note",material.origin != "artifact",material.space != "inbox"{Button(L("添加记忆","Add memory")){memory=true}};Button(L("关闭","Close")){dismiss()}.keyboardShortcut(.cancelAction)};if let file=material.file,file.hasSuffix(".pdf"){PDFPane(url:db.root.appendingPathComponent("Originals").appendingPathComponent(file))}else{ScrollView{Text(material.original.isEmpty ? L("原件已保存，未解析出文本。","Original saved. No text could be extracted."):material.original).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding()}};Text(L("来源：","Source · ")+material.source+" · "+(material.locator ?? L("原始段落","Original passage"))).font(.caption).foregroundStyle(.secondary)}.padding(20).frame(width:760,height:530).sheet(isPresented:$memory){MemoryEditor(material:material).environmentObject(db)}}
}
struct PDFPane:NSViewRepresentable {
    let url:URL
    func makeNSView(context:Context)->PDFView{let v=PDFView();v.autoScales=true;v.displayMode = .singlePageContinuous;v.document=PDFDocument(url:url);return v}
    func updateNSView(_ v:PDFView,context:Context){}
}

struct GateEditor:View {
    @EnvironmentObject var db:LibraryStore
    @Environment(\.dismiss) var dismiss
    let candidate:Candidate
    @State var page="1"
    @State var quote=""
    @State var pass=true
    @State var confirmed=false
    @State var error=""
    var body:some View{VStack(alignment:.leading,spacing:14){HStack{Text("人工核验硬条件").font(.title2.bold());Spacer();Button("取消"){dismiss()}};Text(db.currentRun?.required ?? "").font(.headline);if let f=candidate.cachedFile{Button("打开本轮固定 PDF"){NSWorkspace.shared.open(db.root.appendingPathComponent("PaperCache").appendingPathComponent(f))}};TextField("PDF 页码（从 1 开始）",text:$page).textFieldStyle(.roundedBorder);TextField("粘贴该页支持判断的精确原句",text:$quote,axis:.vertical).lineLimit(3...7).textFieldStyle(.roundedBorder);Toggle("满足全部硬条件（关闭表示未满足）",isOn:$pass);Toggle("我已阅读方法/实验，确认原句足以支持对全部条件的上述判断",isOn:$confirmed);Text("代码会校验页码与原句是否存在；语义判断由你确认。未确认的条件仍为 unknown。").font(.caption).foregroundStyle(.secondary);if !error.isEmpty{Text(error).foregroundStyle(.red)};Button("保存核验") {do{try db.verify(candidate,page:Int(page) ?? 0,quote:quote,pass:pass,confirmed:confirmed);dismiss()}catch{self.error=error.localizedDescription}}.buttonStyle(.borderedProminent).tint(.teal).disabled(!confirmed)}.padding(26).frame(width:620)}
}

struct ChatHome:View {
 @EnvironmentObject var db:LibraryStore
 @State var draft=""
 @State var editor=""
 var body:some View {
  VStack(spacing:0){
   ScrollViewReader {proxy in ScrollView{LazyVStack(alignment:.leading,spacing:20){
    if db.state.chats.filter({$0.space==db.space}).isEmpty {VStack(alignment:.leading,spacing:14){Text("今天想研究什么？").font(.largeTitle.bold());Text("说说你的问题，或放一篇论文进来，我们一起找下一步。").foregroundStyle(.secondary);Button("推荐几篇能启发我当前研究的论文"){Task{await db.converse("推荐几篇能启发我当前研究的论文")}}.buttonStyle(.bordered)}.padding(.vertical,55)}
    ForEach(db.state.chats.filter{$0.space==db.space}){e in VStack(alignment:.leading,spacing:8){Text(e.role=="user" ? "你":"Paper-Aid").font(.caption.bold()).foregroundStyle(.secondary);Text(e.text).textSelection(.enabled)}.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(e.role=="user" ? Color.teal.opacity(0.07):.clear).clipShape(RoundedRectangle(cornerRadius:14)).id(e.id)}
    if let run=db.currentRun {ForEach(Array(run.papers.filter{run.required.isEmpty || $0.gate.hasPrefix("pass")}.prefix(3))){c in VStack(alignment:.leading,spacing:10){Text(c.title).font(.headline);Text("\(c.authors) · \(String(c.year))").font(.caption).foregroundStyle(.secondary);Text(c.chatSummary ?? "这篇的公开摘要与这个问题有关，可以先看看；方法还需要核对。").font(.callout);HStack{Button("读原文"){openURL(c.url)};Menu("这篇不合适"){Button("太泛，贴近当前研究"){db.feedback("too_broad")};Button("太窄，拓宽方向"){db.feedback("too_narrow")};Button("证据不够"){db.say("已记录：证据不足。这不会改变长短期权重。")}}}.padding(18).background(.teal.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius:14))}}}
   }.padding(28).frame(maxWidth:850).frame(maxWidth:.infinity)}.onChange(of:db.state.chats.count){_,_ in if let id=db.state.chats.last?.id{proxy.scrollTo(id,anchor:.bottom)}}}
   if db.busy {HStack{ProgressView().controlSize(.small);Text(db.phase).font(.caption);Spacer()}.padding(.horizontal,28)}
   HStack(alignment:.bottom){Menu{Button("选文件夹"){presentFolderPicker(db)};Button("存链接"){editor="link"}}label:{Image(systemName:"plus.circle").font(.title2)}.menuStyle(.borderlessButton).frame(width:36);TextField("和 Paper-Aid 聊聊…",text:$draft,axis:.vertical).lineLimit(1...5).textFieldStyle(.plain).padding(12).onSubmit{send()};Button{send()}label:{Image(systemName:"arrow.up.circle.fill").font(.title)}.buttonStyle(.plain).tint(.teal).disabled(db.busy || clean(draft).isEmpty)}.padding(12).background(Color(nsColor:.controlBackgroundColor)).clipShape(RoundedRectangle(cornerRadius:18)).padding(22)
  }.sheet(isPresented:Binding(get:{!editor.isEmpty},set:{if !$0{editor=""}})){EditorSheet(kind:editor).environmentObject(db)}
 }
 func send(){let m=draft;draft="";Task{await db.converse(m)}}

}
