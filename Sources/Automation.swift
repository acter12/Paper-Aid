import Foundation
import PDFKit

struct SemanticEvidence:Codable {var page:Int;var quote:String;var claim:String}
struct SemanticProfile:Codable {
 var letter:[String:String]? = nil
 var problem:String;var method:String;var setup:String;var result:String;var limits:String
 var evidence:[SemanticEvidence];var conditions:[ConditionDecision];var readerNote:String? = nil;var relevance:String? = nil
}
struct ConditionDecision:Codable {var condition:String;var verdict:String;var evidence:[SemanticEvidence]}

extension PaperAPI {
 static func crossref(_ query:String) async throws -> [Candidate] {
  var u=URLComponents(string:"https://api.crossref.org/works")!;u.queryItems=[.init(name:"query",value:query),.init(name:"rows",value:"20")]
  let data=try await load(URLRequest(url:u.url!,timeoutInterval:18))
  guard let root=try JSONSerialization.jsonObject(with:data) as? [String:Any],let message=root["message"] as? [String:Any],let items=message["items"] as? [[String:Any]] else{return []}
  return items.compactMap{r in
   guard let title=(r["title"] as? [String])?.first,let doi=r["DOI"] as? String else{return nil}
   let authors=(r["author"] as? [[String:Any]] ?? []).prefix(3).map{(($0["given"] as? String ?? "")+" "+($0["family"] as? String ?? ""))}.joined(separator:", ")
   let date=r["published"] as? [String:Any];let year=(date?["date-parts"] as? [[Int]])?.first?.first ?? 0
   return Candidate(id:"doi:"+doi.lowercased(),title:title,authors:authors,year:year,abstract:plain(r["abstract"] as? String ?? ""),url:"https://doi.org/"+doi,pdf:nil,aliases:["doi:"+doi.lowercased()],indexSource:"Crossref")
  }
 }
}
@MainActor extension LibraryStore {
 func converse(_ message:String) async {
  guard !busy,!clean(message).isEmpty else{return}
  let m=message.lowercased()
  if currentRun?.pick != nil,["find another","another paper","find another paper","换一篇","再推荐一篇","我读过了","这篇我看过了"].contains(clean(m)) {
   say(message,role:"user");await findAnother();return
  }
  if currentRun != nil && ["find related work","再找相邻工作","再找相邻","候选里没有","换个方向搜","漏搜","补搜"].contains(where:m.contains) {
   say(message,role:"user");await expandSearch();return
  }
  if currentRun != nil && ["save this balance","以后这个工作区也这样","记住这次权重"].contains(where:m.contains) {
   say(message,role:"user");saveWeight();return
  }
  if ["记住","请记住","帮我记住","我的长期方向是","我的长期研究方向是","remember "].contains(where:clean(m).hasPrefix) && !m.contains("？") && !m.contains("?") {
   say(message,role:"user")
   if let note=addNote(message,title:L("对话中的研究判断","Research observation from chat"),authorConfirmed:true) {
    let count=applyPersonalNotes(note.id)
    if count==0 && state.intelligent==true {await analyzeLibrary()}
    say(count>0 || state.cards.contains(where:{$0.sources.contains(note.id)}) ? L("这个判断我记下了。接下来找论文时，我会带着这个问题看。","I’ll keep this in mind when I look for papers."):L("我先留着这句原话，和相关材料放在一起。","I’ll keep your exact words with the related materials."),in:state.materials.first{$0.id==note.id}?.space)
   }
   return
  }
  if currentRun != nil && m.contains("拓宽") && (m.contains("这几篇") || m.contains("这批")) {say(message,role:"user");feedback("too_narrow");return}
  if m.contains("太泛") || m.contains("太窄") {say(message,role:"user");feedback(m.contains("太泛") ? "too_broad":"too_narrow");return}
  let followUp=["why did you recommend","why recommend","you recommended","you suggest","don’t recommend","do not recommend","don’t search","do not search","为什么推荐","怎么推荐","推荐理由","推荐这篇的原因","你推荐的","推荐给我的","之前推荐","刚才推荐","推荐系统","推荐算法","推荐模型","推荐的论文","不要推荐","先别推荐","不用找","先不找"].contains(where:m.contains)
  let searchRequest=["找一篇","找篇","找几篇","找论文","论文搜索","推荐","多给我","只看当前","只看长期"].contains(where:m.contains) ||
   m.range(of:#"^(?:(?:could|can|would) you )?(?:please )?(?:find (?:me )?(?:(?:a|one|some|new|recent|relevant) )?(?:papers?|articles?|studies|research|work|literature)\b|recommend (?:me )?(?:(?:a|some|new|recent|relevant) )?(?:papers?|articles?|studies|literature)\b|search (?:for |papers?\b))"#,options:.regularExpression) != nil || (m.contains("找") && m.contains("论文"))
  if searchRequest && !followUp {
   say(message,role:"user")
   let contextSpace=researchSpace
   let routes=discoveryRoutes(in:contextSpace)
   let generic=["find a paper","find papers","recommend a paper","recommend papers","找一篇","找一篇论文","推荐最值得读的一篇","推荐几篇能启发我当前研究的论文","找论文","推荐论文","推荐"].contains(clean(m))
   let fallback=state.intelligent==true && !generic && routes.isEmpty && publicRoutes(message).isEmpty ? (await planSearch(message,space:contextSpace))?.queries.compactMap(PaperAPI.publicQuery).first:nil
   let q=fallback ?? publicRoutes(message).first ?? routes.first ?? (generic && LocalReader.ready && !leadingQuestions(contextSpace).isEmpty ? "research methods":"")
   guard !q.isEmpty else{say(L("还没找到能用的检索词。选一个研究文件夹，我会从里面找线索。","I need a few more search terms. Try a method name or choose a research folder."));return}
   phase=L("正在查找和这个问题相关的论文","Looking for papers on this question")
   let requirement=(m.contains("必须") || m.contains("must ")) ? message : ""
   let alpha:Double
   if ["只看当前","只看眼前","只服务当前"].contains(where:{m.contains($0)}){alpha=1}
   else if ["只看长期","沿长期方向"].contains(where:{m.contains($0)}){alpha=0}
   else if ["拓宽","多给我一些长期"].contains(where:{m.contains($0)}){alpha=0.60}
   else if generic && !state.cards.contains(where:{$0.space==contextSpace}){alpha=0}
   else{alpha=state.weights[contextSpace] ?? 0.85}
   await search(query:q,intent:alpha==0 || generic ? "":message,required:requirement,alpha:alpha,extras:true,workspace:contextSpace)
   return
  }
  guard hasChatKey else {notice=Self.chatKeyMessage;return}
  say(message,role:"user")
  await colleagueReply(message)
 }
}
