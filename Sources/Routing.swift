import Foundation
import PDFKit

@MainActor extension LibraryStore {
 @discardableResult func ensureInbox()->String {
  if !state.spaces.contains(where:{$0.id=="inbox"}){state.spaces.append(Workspace(id:"inbox",name:"待归类",routes:[]))}
  return "inbox"
 }
 func routingText(_ material:Material)->String {
  if material.kind=="paper" {return material.title+"\n"+String(material.original.components(separatedBy:"[PDF 第 2 页]").first?.prefix(6500) ?? "")}
  if material.kind=="note",material.authorConfirmed==true || material.file != nil {
   let owned=noteAuthoredText(material.original)
   return material.title+"\n"+owned
  }
  return material.title
 }
 func scoreDirections(_ text:String,title:String)->[(Workspace,Int)] {
  let t=plain(text).lowercased(),head=plain(title).lowercased()
  return state.spaces.filter{$0.id != "inbox" && $0.name != "资料存档"}.map { w in
   let name=titleKey(w.name)
   var score=name.count>=3 && titleKey(text).contains(name) ? 8:0
   let terms=Set(tokens(w.name+" "+w.routes.joined(separator:" "))).filter{$0.count>=4 && !["study","paper","research","model","language","evaluation"].contains($0)}
   let found=terms.filter{t.contains($0)}
   if found.count>=2 {score += found.count*2 + found.filter{head.contains($0)}.count}
   return (w,score)
  }.sorted{$0.1==$1.1 ? $0.0.id<$1.0.id : $0.1>$1.1}
 }
 func publicRoutes(_ name:String)->[String] {
  let allowed:Set<String>=["quantum","error","correction","graph","neural","network","networks","protein","folding","retrieval","memory","activation","steering","language","models","model","evaluation","learning","robotics","causal","inference","recommendation","agent","agents","evidence","planning"]
  let words=tokens(name).filter{allowed.contains($0)}
  let unique=NSOrderedSet(array:words).array as? [String] ?? []
  return unique.count>=2 ? [unique.prefix(8).joined(separator:" ")] : []
 }
 func explicitDirection(_ m:Material)->String? {
  guard m.kind=="note",m.authorConfirmed==true else{return nil}
  let text=routingText(m)
  let patterns=[#"(?:我的?(?:新|明确的|长期)?研究方向|新方向)(?:是|为|：|:)[ ]*([^。\n，,；;]{3,60})"#,#"(?i)my (?:explicit )?(?:long-term )?(?:research )?direction is ([^.!\n]{3,80})"#]
  for pattern in patterns {
   let r=try! NSRegularExpression(pattern:pattern)
   if let hit=r.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),let range=Range(hit.range(at:1),in:text){return clean(String(text[range]))}
  }
  return nil
 }
 @discardableResult func routeMaterial(_ id:String,context:String?=nil)->String {
  guard let i=state.materials.firstIndex(where:{$0.id==id}) else{return "inbox"}
  if state.materials[i].classificationState==nil || state.materials[i].classificationLocked==true{return state.materials[i].space}
  let m=state.materials[i],text=context ?? routingText(m)
  var target=ensureInbox(),reason=L("线索不足，先保全在待归类。","Saved for review. More context is needed.")
  if m.kind=="note",m.file != nil {
   let origin=PersonalNotes.provenance(m)
   state.materials[i].origin=origin
   if origin != "personal" {
    state.materials[i].space=target
    state.materials[i].classificationState="reference"
    state.materials[i].classificationReason=origin=="artifact" ? "实验资料 · 仅本地保存":"作者待核实 · 仅本地保存"
    save()
    return target
   }
  }
  // The project analysis creates directions. A filename is not a seed for that analysis.
  if state.intelligent==true && state.modelPermission && m.folderID != nil {
   state.materials[i].space=target;state.materials[i].classificationState="pending";save()
   return target
  }
  let explicit=explicitDirection(m)
  let scores=scoreDirections(explicit ?? text,title:explicit ?? m.title)
  if let best=scores.first,best.1>=2,best.1-(scores.dropFirst().first?.1 ?? 0)>=2 {
   target=best.0.id;reason=L("本地依据题目、摘要或笔记中的研究线索，与「"+best.0.name+"」相符。","Matched to “"+best.0.name+"” using the title, abstract or notes on this Mac.")
  } else if let explicit,explicit.count>=3 {
   let id="direction-"+String(hash(Data(titleKey(explicit).utf8)).prefix(12))
   if !state.spaces.contains(where:{$0.id==id}){state.spaces.append(Workspace(id:id,name:explicit,routes:publicRoutes(explicit)))}
   target=id;reason=L("本人明确陈述了新的研究方向；仅建立分类，不据此冒充长期偏好。","New research area explicitly named in a note. Used for classification only.")
  } else if let best=scores.first,best.1>=2 {
   reason="同时出现多个现有方向的信号，暂不替你选边。"
  } else {
   // At most ten recent neutral records; duplicate bytes/works/notes cannot create independent support.
   let stop:Set<String>=["paper","notes","study","synthetic","benchmark","test","research","draft","results","using","with","from"]
   let words=Set(tokens(m.title)).filter{$0.count>=4 && !stop.contains($0)}
   if words.count>=3 && (m.folderID==nil || m.authorConfirmed==true || m.read) {
    for old in state.materials.filter({$0.id != m.id && $0.space=="inbox" && ($0.folderID==nil || $0.authorConfirmed==true || $0.read)}).suffix(10) {
     if m.work != nil && m.work==old.work{continue}
     if m.file != nil && m.file==old.file{continue}
     if !clean(m.original).isEmpty,!clean(old.original).isEmpty,hash(Data(plain(m.original).utf8))==hash(Data(plain(old.original).utf8)){continue}
     let prior=Set(tokens(old.title)).filter{$0.count>=4 && !stop.contains($0)},common=words.intersection(prior)
     if common.count>=3,Double(common.count)/Double(max(1,min(words.count,prior.count)))>=0.6 {
      let ordered=tokens(m.title).filter{common.contains($0)},name=Array(NSOrderedSet(array:ordered).array as? [String] ?? ordered).prefix(5).joined(separator:" ")
      let id="direction-"+String(hash(Data(name.utf8)).prefix(12))
      if !state.spaces.contains(where:{$0.id==id}){state.spaces.append(Workspace(id:id,name:name,routes:publicRoutes(name)))}
      target=id;reason="两份不同的近期材料给出了共同主题。只给新材料建类，不搬动已有资料或推断立场。";break
     }
    }
   }
  }
  let old=state.materials[i].space
  state.materials[i].space=target;state.materials[i].classificationState=target=="inbox" ? "pending":"assigned";state.materials[i].classificationReason=reason
  generation[old,default:0] += 1;generation[target,default:0] += 1;save()
  return target
 }
 func correctClassification(_ id:String,to target:String) {
  guard state.spaces.contains(where:{$0.id==target}),let i=state.materials.firstIndex(where:{$0.id==id}) else{return}
  let old=state.materials[i].space
  state.materials[i].space=target;state.materials[i].classificationState="corrected";state.materials[i].classificationLocked=true;state.materials[i].classificationReason="由你纠正归类；不会被自动分类覆盖。"
  for j in state.cards.indices where state.cards[j].sources==[id]{state.cards[j].space=target}
  for j in state.durable.indices where state.durable[j].sources.contains(id){
   if state.durable[j].sources==[id]{state.durable[j].space=target}else{state.durable[j].status="inactive";state.durable[j].formation += "；部分来源被用户改到其他方向，暂停使用。"}
  }
  trimCards(&state.cards,space:target);generation[old,default:0] += 1;generation[target,default:0] += 1;currentRun=nil;save()
 }
 func resolveLink(_ id:String) async {
  guard let m=state.materials.first(where:{$0.id==id}),m.locator==nil,let work=m.work else{return}
  guard work.hasPrefix("arxiv:") || work.hasPrefix("doi:") || publicOpenAlexID(m.original) != nil else{return}
  guard !resolvingLinks.contains(id) else{return}
  lastLinkFailure=nil;resolvingLinks.insert(id);routingCount += 1;defer{routingCount -= 1;resolvingLinks.remove(id)}
  do {
   let lookup=work.hasPrefix("arxiv:") ? "https://doi.org/10.48550/arxiv."+String(work.dropFirst(6)) : work.hasPrefix("doi:") ? "https://doi.org/"+String(work.dropFirst(4)) : publicOpenAlexID(m.original)!
   let encoded=lookup.addingPercentEncoding(withAllowedCharacters:CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn:"?#")))!
   let bytes=try await PaperAPI.load(URLRequest(url:URL(string:"https://api.openalex.org/works/"+encoded)!,timeoutInterval:18))
   guard let object=try JSONSerialization.jsonObject(with:bytes) as? [String:Any],let title=object["title"] as? String,!title.isEmpty,object["id"] as? String != nil,let i=state.materials.firstIndex(where:{$0.id==id}) else{throw Failure.message("题录不完整")}
   let index=object["abstract_inverted_index"] as? [String:[Int]] ?? [:]
   let abstract=index.flatMap{word,positions in positions.map{($0,word)}}.sorted{$0.0<$1.0}.map(\.1).joined(separator:" ")
   state.materials[i].title=title;state.materials[i].locator="OpenAlex 以作品标识精确核对的公开题录（原始链接已保全）";save()
   routeMaterial(id,context:title+"\n"+abstract);notice=L("已核对论文题目，链接已保存。","Paper title verified. Link saved.");scheduleAnalysis()
  }catch{if let i=state.materials.firstIndex(where:{$0.id==id}){state.materials[i].classificationReason=L("链接已保全，公开题录暂不可用；仍留待归类。","Link saved. Metadata unavailable. Awaiting classification.");lastLinkFailure=id;notice=L("链接已保存，暂时查不到论文题目。","Link saved. Couldn’t verify the paper title.");save()}}
 }
}

struct JournalSource:Codable {var title:String;var url:String;var locator:String;var revision:String?;var quote:String}
struct SelectionRecord:Codable {
 var runID:String, paperID:String, recent:[String], lasting:[String], count:Int, alpha:Double
 var short:Double?,long:Double?,coverage:String,limits:String,adjustment:String,comparison:String
}
struct ResearchJournal:Codable,Identifiable {var id:String;var space:String;var date:Date;var question:String;var summary:String;var sources:[JournalSource];var disposition:String;var selection:SelectionRecord?=nil}
@MainActor extension LibraryStore {
 func appendJournal(_ run:Run,paper:Candidate?,automatic:Bool,adjustment:String="") {
  guard let chosen=paper else{return}
  let history=state.journals ?? []
  if adjustment.isEmpty,history.contains(where:{
   $0.space==run.space && $0.selection?.runID==run.id && $0.selection?.paperID==chosen.id
  }) {return}
  // One search can present several papers. Keep its first entry's legacy ID.
  let first=adjustment.isEmpty && !history.contains(where:{$0.id==run.id || $0.selection?.runID==run.id})
  let recent=leadingQuestions(run.space).map(\.topic)
  let topic=recent.first ?? run.queries.first ?? L("研究进展","Research progress")
  let question=run.intent.isEmpty ? topic:run.intent
  var sources=[JournalSource](),summary="本轮没有匹配结果。"
  var disposition="待探索"
  if let p=paper {
   summary=p.journalText ?? p.chatSummary ?? recommendationText(p,in:run.space)
   sources=(p.passages ?? []).map{JournalSource(title:p.title,url:p.url,locator:$0.label,revision:p.revision,quote:$0.quote)}
   for e in p.semanticProfile?.evidence ?? [] where !sources.contains(where:{$0.quote==e.quote}){
    sources.append(JournalSource(title:p.title,url:p.url,locator:e.page>0 ? "PDF 第 "+String(e.page)+" 页":"摘要",revision:p.revision,quote:e.quote))
   }
   if sources.isEmpty {sources=[JournalSource(title:p.title,url:p.url,locator:p.locator,revision:p.revision,quote:p.evidence)]}
   let cited=(p.reasonSources ?? []).map{JournalSource(title:p.title,url:p.url,locator:$0.locator,revision:p.revision,quote:$0.quote)}
   if !cited.isEmpty {sources=cited+sources.filter{old in !cited.contains{$0.quote==old.quote}}}
   disposition=p.collected==true ? "库内论文":"推荐阅读"
  }
  if state.journals==nil{state.journals=[]}
  let lasting=state.durable.filter{$0.space==run.space && $0.status=="active"}.map(\.topic)
  let limits=chosen.gate.hasPrefix("unknown") ? L("还没核实这篇是否满足你的硬条件，暂列为备选。","I haven’t verified all the required criteria. This is an alternative."):chosen.semanticProfile?.limits ?? ""
  var comparison=""
  if let other=run.papers.first(where:{$0.id != chosen.id && PaperAPI.recommendable($0) && (run.required.isEmpty || $0.gate.prefix(4)==chosen.gate.prefix(4))}),
     chosen.score>other.score,let a=chosen.short,let b=other.short,let c=chosen.long,let d=other.long {
   let near=run.alpha*(a-b),far=(1-run.alpha)*(c-d)
   let why=near>0 && far>0 ? L("它在当前问题和长期方向上都更贴近你。","it fits both your current question and your long-term interests more closely."):near>far ? L("它更贴近你眼下的问题，这一点在本轮排序里占了上风。","a closer match to your current question put this paper ahead."):L("它更贴近你长期关注的方向，这一点让它排到了前面。","a closer match to your long-term interests put this paper ahead.")
   comparison=L("与《","Compared with “")+other.title+L("》相比，","”, ")+why
  }
  let snapshot=SelectionRecord(runID:run.id,paperID:chosen.id,recent:recent,lasting:lasting,count:run.papers.count,alpha:run.alpha,short:chosen.short,long:chosen.long,coverage:chosen.coverage,limits:limits,adjustment:adjustment,comparison:comparison)
  state.journals?.append(ResearchJournal(id:first ? run.id:UUID().uuidString,space:run.space,date:first ? run.date:Date(),question:question,summary:summary,sources:sources,disposition:automatic ? "主动推荐":disposition,selection:snapshot))
 }
}

func concise(_ text:String,limit:Int=180)->String {
 let value=clean(text)
 guard value.count>limit else{return value}
 let prefix=String(value.prefix(limit))
 if let cut=prefix.lastIndex(where:{"。；;！!?？\n".contains($0)}),prefix.distance(from:prefix.startIndex,to:cut)>25{return String(prefix[...cut])}
 if let cut=prefix.lastIndex(where:{"，,、 ".contains($0)}),prefix.distance(from:prefix.startIndex,to:cut)>30{return String(prefix[..<cut])+"…"}
 return prefix+"…"
}
@MainActor extension LibraryStore {
 func receive(_ material:Material){receiveBatch([material])}
 func receiveBatch(_ materials:[Material],duplicates:Int=0,failures:Int=0){
  if materials.count==1,let m=materials.first,m.kind=="link",duplicates==0,failures==0 {
   notice=L("链接已保存。","Link saved.")
   if m.work?.hasPrefix("doi:") != true && m.work?.hasPrefix("arxiv:") != true && publicOpenAlexID(m.original)==nil {
    notice=L("链接已保存到本机，普通网页不会自动读取正文。","Link saved locally. Paper-Aid won’t read the webpage automatically.")
   }
   return
  }
  let unreadable=materials.filter{$0.original.isEmpty}.count
  var parts=[String]()
  if !materials.isEmpty {parts.append(L("已保存 \(materials.count) 份原件","Originals saved · \(materials.count)"))}
  if duplicates>0 {parts.append(L("\(duplicates) 份重复，未再添加","Duplicates skipped · \(duplicates)"))}
  if unreadable>0 {parts.append(L("\(unreadable) 份读不到正文，请换用可复制文字的文件","No text found in \(unreadable) files. Try files with selectable text."))}
  if failures>0 {parts.append(L("\(failures) 份未能打开，请检查文件和权限再试","Failed to open \(failures) files. Check files and permissions."))}
  notice=parts.joined(separator:L("，"," · "))
 }
 func importFailure(_ error:Error){notice=L("文件没能打开。请检查权限或换用 PDF、Word、Markdown、TXT 等文件。","Couldn’t open the file. Check permissions or try PDF, Word, Markdown or plain text.")}
 func recommendationText(_ c:Candidate,in s:String,intent:String="",proactive:Bool=false)->String {
  if c.explanationVersion==ReaderNote.version,let note=c.chatSummary {return note}
  if ReaderNote.sources(c).isEmpty {return L("目前只有题录，缺少能核对的原文。","Only citation details are available. There is no passage to check yet.")}
  return L("可以查看论文来源，或请 DeepSeek 结合研究问题说明选文理由。","View the source or ask DeepSeek how this paper relates to your research.")
 }
}

// This separates quoted source material from the author's words; it does not assert who the author is.
struct AuthoredLine {var text:String;var offset:Int;var line:Int}
func noteAuthoredLines(_ text:String)->[AuthoredLine] {
 var closingQuote:String?
 var quotedSection=false,fence:String?,kept=[AuthoredLine](),offset=0
 let original=text as NSString
 var number=0
 for line in text.components(separatedBy:.newlines){
  let crlf=offset>0 && offset<original.length && original.character(at:offset-1)==13 && original.character(at:offset)==10
  defer{if !crlf{number += 1}}
  defer{offset += (line as NSString).length+1}
  let value=clean(line),heading=value.trimmingCharacters(in:CharacterSet(charactersIn:"# *0123456789、.：:"))
  if let marker=["```","~~~"].first(where:{value.hasPrefix($0)}){if fence==marker{fence=nil}else if fence==nil{fence=marker};continue}
  if fence != nil {continue}
  if let end=closingQuote {if value.contains(end){closingQuote=nil};continue}
  if let pair=[("“","”"),("「","」"),("『","』"),("\"","\""),("‘","’")].first(where:{value.contains($0.0)}) {
   if let start=value.range(of:pair.0),!value[start.upperBound...].contains(pair.1){closingQuote=pair.1}
   continue
  }
  if !heading.hasPrefix("我的"),!heading.hasPrefix("本人"),!heading.hasPrefix("我纠正"),!heading.hasPrefix("我决定"),value.range(of:#"^(?:[-*]\s*)?(?:>|》|[^\s：:]{1,16}[：:]\s*我)"#,options:.regularExpression) != nil && !value.hasPrefix("作者") && !value.hasPrefix("姓名") {continue}
  if value.hasPrefix(">") || value.hasPrefix("「") || value.hasPrefix("“") {continue}
  let own=["我自己的判断","我的判断","本人判断","作者自己的","我的研究判断","我的想法","我的问题","我的研究计划","我的理解"].contains(where:{heading.hasPrefix($0)})
  if own {
   quotedSection=false
   if let split=line.firstIndex(where:{$0=="：" || $0==":"}) {
    let start=line.index(after:split)
    kept.append(AuthoredLine(text:String(line[start...]),offset:offset+line[..<start].utf16.count,line:number+1))
   } else {kept.append(AuthoredLine(text:line,offset:offset,line:number+1))}
   continue
  }
  if ["摘录","引文","原文","文献摘录","论文引用","引用段落","对话示例","模型回答","论文摘录","论文原文","引用原文","原文摘录","作者思路","作者观点","论文观点","文献摘要","摘录：","引用：","引用","参考文献","References","Quotes","Excerpts"].contains(where:{heading.hasPrefix($0)}){quotedSection=true;continue}
  if value.hasPrefix(">") || quotedSection{continue}
  kept.append(AuthoredLine(text:line,offset:offset,line:number+1))
 }
 return kept
}
func noteAuthoredText(_ text:String)->String {noteAuthoredLines(text).map(\.text).joined(separator:"\n")}

func publicOpenAlexID(_ text:String)->String? {
 guard let url=URL(string:text),["https","http"].contains(url.scheme ?? ""),url.host?.lowercased()=="openalex.org",url.path.range(of:#"^/W[0-9]+$"#,options:.regularExpression) != nil else{return nil}
 return String(url.path.dropFirst())
}
