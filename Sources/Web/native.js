'use strict';
const svg=name=>`<svg class="ico" aria-hidden="true"><use href="#${name}"/></svg>`;
const esc=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const post=(action,other={})=>window.webkit.messageHandlers.native.postMessage({action,...other});
let data=null,page='home',shelfSpace='all';
const L=(zh,en)=>data?.english?en:zh;
// Localize only controlled metadata. Never translate or rewrite titles, quotations or chat history.
function labelFor(value){
 if(!data?.english||!value)return value;
 const labels={'摘要':'Abstract','仅题录':'Citation only','全文已扫描':'Full text scanned','方法':'Method','结果与对照':'Results and comparisons','适用边界':'Limitations','评价与观察':'Evaluation','记录时间':'Recorded','写作日期':'Written','日期未知':'Date unknown','文件修改时间估算':'Estimated from modification date','实验或程序目录':'Experiment or program folders','配置或凭据':'Configuration or credentials','实验输出':'Experiment outputs','模板或派生内容':'Templates or derivatives','隐藏项':'Hidden files','符号链接':'Symbolic links','应用包':'App bundles','不支持的文件':'Unsupported files','空文件或过大文档':'Empty or oversized files','用户明确设为长期方向':'Explicitly saved as a long-term interest','本人明确长期表达；保留写作日期与原话':'Explicit long-term interest with date and source','跨领域参考':'Cross-disciplinary references'};
 if(Object.hasOwn(labels,value))return labels[value];
 const page=/^PDF 第 (\d+) 页(?: · (.+))?$/.exec(value);
 if(page)return 'PDF p. '+page[1]+(page[2]?' · '+labelFor(page[2]):'');
 return value.replace(/^部分页已扫描（(\d+\/\d+)）$/,'Pages scanned · $1').replace(/^独立原件、不同可靠写作日期的持续表达：(\d+) 处$/,'Independent sources on different dates · $1');
}
const view=document.querySelector('#view');
const modal=document.querySelector('#modal');
const currentSpace=()=>data?.space;
const formatTime=t=>new Date((t+978307200)*1000).toLocaleString(L('zh-CN','en'),{month:'short',day:'numeric',hour:'2-digit',minute:'2-digit'});
function title(name,subtitle){return `<section class="page-title"><h1>${name}</h1><p>${subtitle}</p></section>`;}
function scopeControls(){if(!data.library.spaces.some(w=>w.id!=="inbox"&&w.name!=="资料存档"))return "";return `<div class="actions journal-actions"><select id="workspace" aria-label="${L("研究方向","Research area")}">${data.library.spaces.filter(w=>w.id!=='inbox'&&w.name!=='资料存档').map(w=>`<option value="${esc(w.id)}" ${w.id===currentSpace()?'selected':''}>${esc(w.name)}</option>`).join('')}</select></div>`;}

const $=selector=>document.querySelector(selector);
const button=(action,label,id='',kind='small')=>`<button type="button" class="${kind}" data-action="${action}" data-id="${esc(id)}">${label}</button>`;
const spaceName=id=>data.library.spaces.find(s=>s.id===id&&s.id!=='inbox'&&s.name!=='资料存档')?.name||'';
const selectedFolders=()=>data.library.folders||[];
let draft='',pending=null,waiting=false,requestID=null,scrollChat=null,dialogKind='',lastToast,journalTarget=null;
const foldersButton=()=>selectedFolders().length?button('folders',L('已选文件夹 · ','Folders · ')+selectedFolders().length):'';
const imports=()=>`<div class="quick">${button('folder',svg('book')+L('选文件夹','Choose folder'),'','chip')}${button('files',svg('paper')+L('放文件','Add files'),'','chip')}${button('saveLink',svg('link')+L('存链接','Save link'),'','chip')}</div>`;
function describe(f){
 const scan=(data.scans||data.library.folderScans||[]).slice().reverse().find(s=>s.sourceID===f.id);
 if(!scan)return {label:L('已选中，尚未扫描','Selected, awaiting scan'),details:''};
 const {stage,active,total=0,cursor=0,examined=0,imported=0,duplicates=0,failed=0,selected=0,pending=0,omitted={}}=scan;
 const skipped=Object.entries(omitted).filter(([k])=>!k.includes('不可读'));
 const count=skipped.reduce((n,[,v])=>n+v,0);
 const label=stage==='queued'?L('等待整理','Waiting to scan'):active||data.folderBusy&&['reading','enumerating'].includes(stage)?(data.analyzing?L('正在归类','Classifying files'):stage==='enumerating'?L('正在查找文档','Looking for documents'):`${L('正在读取 ','Reading ')}${cursor} / ${total}`):
 stage!=='complete'?(scan.inaccessible?L('文件夹暂时读不到，请重新选择','Folder unavailable. Select it again.'):L('已暂停，可继续整理','Scan paused. Resume when ready.')):
 failed?`${selected?L('部分文件读取失败','Some files could not be read'):L('读取失败','Could not read files')} · ${failed} ${L('项','')}`:
 !examined&&!total&&!duplicates&&!imported?L('空文件夹','Empty folder'):!total&&!imported&&!duplicates?L('没有可处理的文档','No supported documents'):
 !imported&&duplicates?L('没有新文件，重复的已跳过','Duplicates skipped. No new files.'):selected?`${L('选出 ','Selected ')}${selected} ${L('份研究资料','')}`:
 pending?L('已保存原件，等待归类','Copies saved, awaiting review'):imported?L('已保存原件，暂无入选资料','Copies saved. No selections yet.'):L('没有入选的研究资料','No research materials selected');
 const numbers=`${L('新增 ','Added ')}${imported} ${L('份原件 · 重复 ','· Duplicates ')}${duplicates} · ${L('跳过 ','Skipped ')}${count} · ${L('失败 ','Failed ')}${failed} · ${L('入选 ','Selected ')}${selected}`;
 const detail=[...skipped.map(([k,v])=>esc(labelFor(k))+' '+v+L(' 项',' ')),...(scan.failedNames||[]).map(name=>L('未能读取 ','Could not read ')+esc(name))];
 if(failed)detail.push(L('检查读取权限或换成可复制文字的文件，再重新扫描。','Check permissions or use a file with selectable text, then rescan.'));
 if(pending)detail.push(`${pending} ${L('份还需进一步归类。','still awaiting review.')}`);
 return {scan,label,details:`<p>${numbers}</p>${detail.length?`<details><summary>${L('查看详情','Show details')}</summary>${detail.map(x=>`<p>${x}</p>`).join('')}</details>`:''}`};
}
function folderActions(){
 return selectedFolders().map(f=>{
  const {scan,label,details}=describe(f);
  const resume=scan&&scan.stage!=='complete';
  const action=scan?.inaccessible?button('folder',L('重新选择','Select again')):button(resume?'resumeFolder':'rescan',resume?L('继续整理','Resume'):scan?.failed?L('重试扫描','Retry scan'):L('重新扫描','Rescan'),f.id);
  return `<article class="folder-tile" data-folder="${esc(f.id)}"><strong>${esc(f.name)}</strong>
   <p class="folder-path">${esc(f.path)}</p><div class="folder-info"><b>${esc(label)}</b>${details}</div>
   <div class="actions">${data.folderBusy?(scan?.active?button('pauseFolder',L('暂停整理','Pause')):''):action}
   ${scan?.selected?button('viewShelf',L('查看资料库','View library')):''}
   ${button('deselectFolder',L('取消选中','Deselect'),f.id,'small folder-cross')}</div></article>`;
 }).join('');
}
function showFolders(){
 const body=`<p class="muted">${L('扫描只读取所选目录。取消选中会停止扫描，已保存的资料和记忆仍会保留。','Only selected folders are scanned. Deselecting a folder stops scanning and keeps existing materials and memories.')}</p>${folderActions()||L('<p>还没有选中文件夹。</p>','<p>No folders selected.</p>')}`;
 showDialog('folders',L('已选文件夹','Selected folders'),body,button('folder',L('再选文件夹','Add folder'),'','chip')+button('close',L('完成','Done'),'','primary'));
}
function statusLine(){
 if(data.saveFailed)return L('更改未保存。检查磁盘空间和写入权限后再试。','Changes could not be saved. Check disk space and write permissions.')+button('retrySave',L('重试保存','Retry save'));
 if(data.busy||waiting)return `<span class="progress">${esc(data.phase||L('正在处理你的问题','Working on your question'))}</span>${data.folderBusy?button('pauseFolder',L('暂停整理','Pause')):''}`;
 if(data.routingCount)return L('<span class="progress">正在核对论文题目</span>','<span class="progress">Checking the paper title</span>');
 if(data.searchFailure){
  const prior=data.library.chats.slice().reverse().find(x=>x.role==='user');
  return esc(data.searchFailure)+(data.retrySearch?button('retrySearch',L('重试查找','Retry search')):'')+(prior?button('restore',L('修改问题','Edit question'),prior.id):button('ask',L('修改问题','Edit question')));
 }
 if(data.analysisFailure&&data.pending)return esc(data.analysisFailure)+button('settings',L('设置','Settings'))+button('retryAnalysis',L('重试归类','Retry classification'));
 if(data.notice)return esc(data.notice)+(data.retryLink&&/查不到|couldn’t verify/i.test(data.notice)?button('retryLink',L('重试核对','Retry lookup')):'')+button('dismissNotice',L('知道了','Dismiss'));
 const fs=selectedFolders();
 if(fs.length){
  const rows=fs.map(describe).sort((a,b)=>(b.scan?.started||0)-(a.scan?.started||0));
  const row=rows.find(x=>x.scan?.stage!=='complete')||rows[0];
  const failures=rows.filter(x=>x.scan?.failed>0).length;
  const label=row.label+(failures&&!row.scan?.failed?` · ${failures} ${L('个目录有失败项','folders with errors')}`:'');
  return esc(label)+(row.scan?.selected&&page!=='shelf'?button('viewShelf',L('查看资料库','View library')):button('folders',L('查看详情','Show details')));
 }
 if(data.pending)return `${data.pending} ${L('份资料待归类','awaiting review')}`+button('retryAnalysis',L('继续归类','Continue review'));
 return '';
}
function home(){
 view.innerHTML=`<section class="hero"><h1>${L('最近在想什么？','What’s on your mind?')}</h1>
 <p>${L('选个研究文件夹，我会从已有资料里找线索。也可以直接聊。','Choose a research folder so I can see what you’re working on, or start a conversation.')}</p></section>
 <section class="drop" id="drop"><span>${svg('drop')}${L('拖入 PDF、笔记或链接','Drop PDFs, notes or links here')}</span>${imports()}</section>
 <section class="chat"><header class="chat-head"><strong>${svg('logo')} Paper-Aid</strong><span id="focus"></span>
 <div id="folder-actions"></div><button type="button" data-action="discover" id="discover">${svg('orbit')}<span>${L('找一篇论文','Find a paper')}</span></button></header>
 <div id="phase" class="status" role="status"></div>
 <div class="conversation" id="conversation" tabindex="0" aria-label="${L("研究对话","Research conversation")}" aria-live="polite"></div>
 <form class="composer" id="composer"><textarea id="draft" aria-label="${L("研究问题","Research question")}" rows="1" placeholder="${L("说说你的想法，或问我一个问题…","Share a thought or ask a question…")}" aria-describedby="hint"></textarea>
 <button class="primary" id="send" type="submit">${L('发送','Send')}</button></form></section>
 <footer class="rec-foot"><span id="mode"></span><span id="hint"></span></footer>`;
 const input=$('#draft');
 input.value=draft;
 input.oninput=()=>{draft=input.value;composerState()};
 input.onkeydown=e=>{
  if(e.key==='Enter'&&!e.shiftKey&&!e.isComposing&&e.keyCode!==229){
   e.preventDefault();if(!e.repeat)$('#composer').requestSubmit();
  }
 };
 $('#composer').onsubmit=e=>{
  e.preventDefault();
  const text=input.value.trim();
  if(!text||data.busy||waiting||pending)return;
  if([L('帮我找论文，主题是','Find papers on'),L('我下一步想','My next step is to')].includes(text)){toast(L('把你的想法补充完整，再发送。','Finish your thought before sending.'));return}
  request('send',{text});
 };
}
function request(action,fields={}){
 if(waiting||pending||data.busy||data.loadFailed||data.saveFailed)return false;
 const token=crypto.randomUUID();
 try{
  // Native replies are asynchronous. Acquire the lock only if the bridge accepted the post.
  post(action,{...fields,requestID:token,...(action==='send'?{id:token}:{})});
 }catch{
  toast(L('没有发出请求。请保留草稿再试。','Request failed. Keep your draft and try again.'));
  return false;
 }
 requestID=token;
 waiting=true;
 if(action==='send')pending={id:token,raw:draft};
 composerState();
 return true;
}
window.releaseRequest=token=>{
 if(!requestID||token!==requestID)return;
 requestID=null;
 waiting=false;
 if(pending?.id===token&&(!data.saveFailed||data.accepted!==token)){
  pending=null;
  toast(L('这条消息没有发送，草稿已保留。','Message not sent. Your draft is safe.'));
 }
 if(data)render();
};
function updateFindDialog(){
 if(dialogKind!=='find'||!modal.open)return;
 const confirm=$('#modal-foot [data-action=confirmFind]');
 if(!confirm)return;
 confirm.disabled=!!(waiting||pending||data.busy||data.saveFailed||data.loadFailed);
 $('#find-state').textContent=data.saveFailed?L('请先返回主页重试保存。','Go back to Home and retry saving.'):confirm.disabled?L('正在处理其他任务。问题已保留，完成后可以开始查找。','Your question is saved. You can search once the current task finishes.'):'';
}
function composerState(){
 const input=$('#draft');if(!input)return;
 input.style.height='auto';input.style.height=Math.min(input.scrollHeight+2,104)+'px';
 const busy=waiting||data.busy;
 $('#send').disabled=busy||!!pending||!input.value.trim();
 $('#discover').disabled=busy;
 $('#discover span').textContent=data.run?L('再找一篇','Find another'):L('找一篇论文','Find a paper');
 $('#hint').textContent=data.saveFailed?L('草稿已保留，请先重试保存','Draft kept. Retry saving first.'):busy?L('可以继续写，处理完再发送','Keep writing while I finish.'):L('回车发送 · Shift + 回车换行','Return to send · Shift + Return for a new line');
}
function dropping(){
 const drop=$('#drop');if(!drop)return;
 drop.ondragover=e=>{e.preventDefault();drop.classList.add('drag')};
 drop.ondragleave=()=>drop.classList.remove('drag');
 drop.ondrop=async e=>{
  e.preventDefault();drop.classList.remove('drag');
  const files=[...e.dataTransfer.files],links=e.dataTransfer.getData('text/uri-list')||e.dataTransfer.getData('text/plain');
  const items=[...e.dataTransfer.items];
  if(items.some(x=>x.webkitGetAsEntry?.()?.isDirectory)){toast(L('要整理整个目录，请点「选文件夹」。','Use Choose folder to scan a directory.'));return}
  if(!files.length){if(/^https?:\/\//i.test(links))post('link',{text:links.split('\n')[0].trim()});else toast(L('请拖入文档或完整的网址。','Drop a document or a complete URL.'));return}
  for(const f of files){
   if(f.size>=100000000||!f.size){toast(L('请用小于 100 MB 的非空文件。','Use a nonempty file under 100 MB.'));continue}
   const reader=new FileReader();
   reader.onload=()=>post('file',{name:f.name,base64:String(reader.result).split(',')[1]});
   reader.onerror=()=>toast(L('没有读到这个文件，请点「放文件」重试。','Could not read this file. Try Add files.'));
   reader.readAsDataURL(f);
  }
 };
}

function source(c){
 const used=(c.reasonSources||[]).map(x=>({page:0,quote:x.quote,purpose:L('推荐依据 · ','Evidence · ')+labelFor(x.locator)}));
 const verified=(c.semanticProfile?.evidence||[]).map(x=>({page:x.page,quote:x.quote,purpose:L('作者原文','From the paper')}));
 const sources=[...used,...(c.passages||[]),...verified].filter((x,i,all)=>all.findIndex(y=>y.quote===x.quote)===i);
 if(c.evidence&&!sources.some(x=>x.quote===c.evidence))sources.push({page:0,quote:c.evidence,purpose:labelFor(c.locator)||L('摘要','Abstract')});
 const body=sources.map(x=>{
  const label=x.page>0?L('PDF 第 ','PDF p. ')+x.page+L(' 页 · ',' · ')+labelFor(x.purpose):labelFor(x.purpose);
  const open=x.page>0&&c.cachedFile&&data.run?.papers.some(p=>p.id===c.id)?`<button class="small" data-action="inspectPDF" data-id="${esc(c.id)}" data-page="${x.page}">${L('打开第 ','Open page ')}${x.page} ${L('页','')}</button>`:'';
  return `<details class="paper-evidence"><summary>${esc(label)}</summary><blockquote>${esc(x.quote)}</blockquote>${open}</details>`;
 }).join('');
 return `<div class="source">${/^https?:\/\//i.test(c.url)?`<a href="${esc(c.url)}">${L('查看论文来源 ↗','View source ↗')}</a>`:''}</div>${body}`;
}
function readingInfo(m){
 if(m.kind!=='paper')return '';
 const notes=(m.reading?.notes||[]).map(id=>researchFiles().find(x=>x.id===id)).filter(Boolean);
 if(!notes.length)return '';
 return `<details class="meta"><summary>${L('关联笔记 · ','Related notes · ')}${notes.length} ${L('份','')}</summary>${notes.map(n=>`<button class="small" data-action="material" data-id="${esc(n.id)}">${esc(n.title)}</button>`).join('')}</details>`;
}
function paragraphs(text,title){
 const copy=(text||'').trim().replace('我选《'+title+'》。','').replace('《'+title+'》','').trim();
 return copy.split(/\n+/).filter(Boolean).map(x=>`<p>${esc(x)}</p>`).join('');
}
function readingMessage(p,text){
 const heading=/^https?:/i.test(p.url)?`<a href="${esc(p.url)}">${esc(p.title)}</a>`:esc(p.title);
 return `<div class="reading-letter"><h3>${heading}</h3>${paragraphs(text,p.title)}</div>`;
}
function message(e,paper=null){const user=e.role==='user';return `<div class="msg ${user?'user':''}">${user?'':`<span class="agent-dot">${svg('logo')}</span>`}<div class="msg-body"><div class="meta">${user?L('我','You'):paper?L('上次推荐','Previous pick'):'Paper-Aid'} · ${formatTime(e.date)}</div><div class="bubble">${paper?readingMessage(paper,e.text):esc(e.text)}${paper?source(paper):''}${e.memoryReview?`<div class="actions"><button class="small" data-action="showMemory" data-id="${esc(e.space)}">${L('查看研究记忆','View memory')}</button></div>`:''}</div></div></div>`;}
function interestWeights(c,alpha){
 const w=Math.round(alpha*100);
 if(c.short!=null&&c.long!=null)return `${L('考虑短期兴趣 ','Current interests ')}${w}% · ${L('长期兴趣 ','Long-term interests ')}${100-w}%`;
 return c.long!=null?L('考虑长期兴趣','Long-term interests'):c.short!=null?L('考虑短期兴趣','Current interests'):L('按研究主题探索','Topic search');
}
function journalFor(run,paper){
 return (data.library.journals||[]).findLast(n=>n.sources.length&&n.space===run.space&&
  n.selection?.runID===run.id&&n.selection?.paperID===paper.id);
}
const destinations=new Map(),reconsider=new Set();
function downloadOffer(r,c){
 const fs=selectedFolders(),id=c.id;
 if(data.onShelf)return L('<p class="meta">这篇已在你选的文件夹中。</p>','<p class="meta">This paper is already in a selected folder.</p>');
 if(data.declined&&!reconsider.has(r.id))return L('<p class="meta">暂时不下载。</p>','<p class="meta">Download skipped.</p>')+button('offerAgain',L('改主意了，下载 PDF','Download PDF after all'),id);
 const skip=button('declinePaper',L('暂时不用','Not now'),id);
 if(!c.cachedFile&&!/^https:\/\/(arxiv\.org|export\.arxiv\.org|aclanthology\.org|openreview\.net|proceedings\.mlr\.press|openaccess\.thecvf\.com)\//i.test(c.pdf||''))return L('<p class="meta">暂时没有可直接下载的 PDF。可以从论文来源保存，重新扫描后会识别。</p>','<p class="meta">No direct PDF available. Save it from the source, then rescan the folder.</p>');
 if(!fs.length)return L('<div class="pdf-offer">要把这篇下载到研究文件夹吗？','<div class="pdf-offer">Save this paper to a research folder?')+button('folder',L('选择文件夹','Choose folder'))+skip+'</div>';
 const selected=destinations.get(r.id+id)||data.destination;
 const chosen=fs.find(f=>f.id===selected);
 const options=fs.map(f=>'<option value="'+esc(f.id)+'" '+(f===chosen?'selected':'')+'>'+esc(fs.filter(x=>x.name===f.name).length>1?f.path:f.name)+'</option>').join('');
 return L('<div class="pdf-offer"><span>要把这篇论文下载到</span><select id="destination" aria-label="下载到已选文件夹" title="','<div class="pdf-offer"><span>Save this paper to</span><select id="destination" aria-label="Save to a selected folder" title="')+esc(chosen?.path||L('选择文件夹','Choose folder'))+'"><option value="" disabled '+(!chosen?'selected':'')+L('>选择文件夹</option>','>Choose folder</option>')+options+L('</select><span>吗？</span><button type="button" class="chip" data-action="downloadPaper" data-id="','</select><span>?</span><button type="button" class="chip" data-action="downloadPaper" data-id="')+esc(id)+L('">下载 PDF</button>','">Download PDF</button>')+skip+'</div>';
}
function recommendations(){
 const r=data.run;
 if(!r)return '';
 const c=data.pickID?r.papers.find(p=>p.id===data.pickID):r.papers.find(p=>!r.required||p.gate.startsWith('pass'))||r.papers.find(p=>p.gate.startsWith('unknown'));
 if(!c)return '';
 const note=journalFor(r,c);
 const topic=r.intent||note?.question||r.queries?.[0]||'';
 const factors=[spaceName(r.space),topic,interestWeights(c,r.alpha)].filter(Boolean).join(' · ');
 const written=c.explanationVersion===data.noteVersion&&c.chatSummary;
 const body=written||data.noteStatus||(!data.hasEvidence?L('目前只有题录，缺少能核对的原文。','Only citation details are available. There is no passage to check yet.'):data.canExplain?L('可以请 DeepSeek 对照你的研究问题，解释为什么选这篇。','Ask DeepSeek how this paper relates to your question.'):L('填写 DeepSeek API Key 后可以生成推荐理由。','Add your DeepSeek API key to get a personalized explanation.'));
 const noteAction=written||data.writingNote||!data.hasEvidence?'':button('whyPaper',!data.canExplain?L('填写 API Key','Add API key'):data.noteStatus?L('重试推荐理由','Retry explanation'):L('为什么推荐这篇？','Why this paper?'),c.id,'chip');
 const buttons=`<div class="actions">${noteAction}<button class="small" data-action="explain">${L('举例讲讲原理','Explain with an example')}</button><button class="small" data-action="contrast">${L('和文件夹里的论文比呢？','Compare with my papers')}</button>${c.short!=null&&c.long!=null?L('<button class="small" data-action="feedback" data-id="too_broad">贴近当前问题</button><button class="small" data-action="feedback" data-id="too_narrow">拓宽一些</button><button class="small" data-action="saveWeight">记住这次权重</button>','<button class="small" data-action="feedback" data-id="too_broad">Focus on this question</button><button class="small" data-action="feedback" data-id="too_narrow">Broaden the search</button><button class="small" data-action="saveWeight">Save this balance</button>'):''}<button class="small" data-action="expand">${L('再找相邻工作','Find related work')}</button>${button("journal",L("选文依据","See evidence"),note?.id||'')}</div>`;
 return `<div class="msg top-paper"><span class="agent-dot">${svg('logo')}</span><div class="msg-body"><div class="meta">${data.searchFailure||data.busy?L('上次推荐','Previous pick'):r.required&&!c.gate.startsWith('pass')?L('备选 · 条件待核实','Alternative · Criteria unverified'):data.onShelf?L('文件夹中的论文','In your folder'):r.proactive?L('主动推荐','Suggested for you'):L('推荐阅读','Recommended')} · ${esc(factors)}</div><div class="bubble">${readingMessage(c,body)}${downloadOffer(r,c)}${source(c)}</div>${buttons}</div></div>`;
}

function updateHome(){
 const conv=$('#conversation'),run=data.run;
 const entries=data.library.chats.filter(e=>!(e.role==='assistant'&&e.text.includes('本地编码器：')&&e.text.includes('OpenAlex')));
 let shown=false;
 let html=entries.map(e=>{
  if(run&&(e.recommendationRunID===run.id||(run.proactive&&e.paper&&!e.recommendationRunID&&e.space===run.space&&e.date>=run.date))){
   if(shown)return '';shown=true;return recommendations();
  }
  return message(e,e.paper);
 }).join('');
 if(!shown&&run)html+=recommendations();
 const last=entries.at(-1),prev=entries.at(-2);
 if(prev?.role==='user'&&last?.role==='assistant'&&/DeepSeek|最想解决哪个研究问题/.test(last.text)&&!last.paper){
  html+=`<div class="follow">${button('restore',L('修改问题','Edit question'),prev.id)}${last.text.includes('DeepSeek')?button('settings',L('检查设置','Check settings')):''}</div>`;
 }
 if(!html){
  const previous=(data.library.journals||[]).slice().reverse().find(n=>n.sources.length&&n.space===currentSpace());
  html=previous?`<div class="starter"><h2>${L('上次推荐','Previous pick')}</h2>${esc(previous.sources[0].title)}<br>${button('journal',L('回看推荐手记','View journal'),previous.id)}</div>`:
  `<div class="starter"><h2>${svg('logo')} ${L('一起看看最近的进展','Let’s catch up')}</h2><p>${L('有了研究线索，我会主动分享值得一起看的论文。','Once I know a little about your research, I’ll suggest papers worth reading together.')}</p><div class="actions">${button('example',L('帮我找关于…的论文','Find papers on…'),'','chip')}${button('idea',L('我下一步想…','My next step is to…'),'','chip')}</div></div>`;
 }
 const focus=spaceName(data.researchSpace||data.space);
 $('#focus').textContent=focus?L('选文方向 · ','Research area · ')+focus:'';
 $('#focus').title=focus;
 patch($('#folder-actions'),foldersButton());
 patch($('#phase'),statusLine());
 patch($('#mode'),data.library.modelPermission?L('已启用 DeepSeek','DeepSeek on')+button('settings',L('设置','Settings')):L('DeepSeek 未启用 · 可用本机整理和公开检索','DeepSeek off · Local indexing and public search available')+button('settings',L('设置','Settings')));
 composerState();
 if(conv._html!==html){
  const bottom=conv.scrollHeight-conv.scrollTop-conv.clientHeight<60,old=conv.scrollTop;
  const key=run ? run.id+':'+(data.pickID||'') : '';
  const previous=conv.dataset.pick;
  patch(conv,html);
  const pick=conv.querySelector('.top-paper');
  if(scrollChat!==null){conv.scrollTop=scrollChat;scrollChat=null}
  else if(pick&&(previous!==key||conv.dataset.awaiting==="1"&&run?.papers?.[0]?.chatSummary&&bottom)&&pick===conv.lastElementChild)conv.scrollTop+=pick.getBoundingClientRect().top-conv.getBoundingClientRect().top-12;
  else conv.scrollTop=bottom?conv.scrollHeight:old;
  conv.dataset.pick=key;conv.dataset.awaiting=data.writingNote?"1":"0";
 }
}
function patch(el,html){
 if(el._html===html)return;
 const key=d=>(d.closest('[data-folder]')?.dataset.folder||d.closest('.msg')?.querySelector('h3')?.textContent||'')+'|'+d.querySelector('summary')?.textContent;
 const open=new Set([...el.querySelectorAll('details[open]')].map(key));
 const active=el.contains(document.activeElement)?document.activeElement.dataset:null;
 el.innerHTML=html;el._html=html;
 if(open.size)el.querySelectorAll('details').forEach(d=>{if(open.has(key(d)))d.open=true});
 if(active?.action)[...el.querySelectorAll('[data-action]')].find(b=>b.dataset.action===active.action&&b.dataset.id===active.id)?.focus({preventScroll:true});
}

const groupsForLanguage=()=>({all:L('全部资料','All materials'),useful:L('推荐选文参考','Relevant papers')});
function researchFiles(){
 const ids=new Set(data.visibleIDs);
 return data.library.materials.filter(m=>ids.has(m.id));
}
function direction(m){

 return data.library.spaces.find(w=>w.id===m.space&&w.id!=='inbox'&&w.name!=='资料存档');
}
function shelfRow(m,pick){
 const cue=m.assessment?.use||m.assessment?.reason||'';
 const connection=pick?`<div class="paper-fit">${pick.topic?`<p><strong>${esc(pick.kind)}</strong>　${esc(pick.topic)}</p>`:''}${cue?`<p>${esc(cue)}</p>`:''}</div>`:'';

 const w=direction(m);
 const type=data.local?.[m.id]?(m.kind==='paper'?L('论文 · 本机识别','Paper · Detected locally'):m.kind==='link'?L('论文链接','Paper link'):L('研究资料 · 本机识别','Research material · Detected locally')):({paper:L('论文','Paper'),note:L('研究笔记','Research note'),personal:L('研究笔记','Research note'),background:L('参考资料','Reference')})[m.origin]||({paper:'PDF',link:L('链接','Link')})[m.kind]||L('文档','Document');
 const path=[data.library.folders?.find(f=>f.id===m.folderID)?.name,m.relativePath||m.source].filter(Boolean).join(' / ');
 const reason=data.local?.[m.id]||m.assessment?.reason||(!m.classificationLocked&&m.classificationReason)||'';
 const more=reason||path||m.assessment?.anchor;
 return `<article class="row shelf-row" data-item="${esc(m.id)}">${svg(m.kind==='paper'?'paper':m.kind==='link'?'link':'note')}
 <div><div class="shelf-meta">${esc(pick?pick.basis:type)}${!pick&&w?`<span>${esc(w.name)}</span>`:''}</div>
 <strong>${esc(m.title)}</strong>${m.read?L('<span class="meta"> · 已在文件夹中</span>','<span class="meta"> · In folder</span>'):''}${connection}${readingInfo(m)}
 ${more?`<details class="file-info"><summary>${L('来源与归类依据','Source and classification')}</summary>${path?`<p>${esc(path)}</p>`:''}${reason?`<p>${esc(reason)}</p>`:''}${m.assessment?.anchor?`<blockquote>${esc(m.assessment.anchor)}</blockquote>`:''}</details>`:''}</div>
 <button class="small" data-action="material" data-id="${esc(m.id)}">${L('查看','View')}</button>
 </article>`;
}
function shelf(){
 const groups=groupsForLanguage();
 const files=researchFiles();
 const picks=new Map((data.shelfPicks||[]).map(p=>[p.id,p]));
 const selected=new Set(picks.keys());
 const bins=new Map(Object.keys(groups).map(k=>[k,[]]));
 const topics=new Map();
 for(const m of files){
  bins.get('all').push(m);if(selected.has(m.id))bins.get('useful').push(m);
  const w=direction(m);
  if(w){const k='w:'+w.id;if(!bins.has(k)){bins.set(k,[]);topics.set(k,w.name)}bins.get(k).push(m)}
 }
 if(!bins.has(shelfSpace))shelfSpace='all';
 const chosen=bins.get(shelfSpace);
 const tab=([k,label])=>`<button type="button" data-action="filter" data-id="${esc(k)}" aria-pressed="${k===shelfSpace}">${esc(label)} <span>${bins.get(k).length}</span></button>`;
 const workspace=data.library.spaces.find(w=>w.id===currentSpace()&&w.id!=='inbox');
 const help=shelfSpace==='useful'?(data.matching?L('正在匹配馆藏论文…','Matching papers…'):esc(workspace?.name||'')+(chosen.length?(data.shelfPicks.some(p=>p.topic)?L(' · 按相关性排列',' · By relevance'):L(' · 同方向馆藏',' · In this research area')):'')):'';
 const list=chosen.slice().reverse();
 if(shelfSpace==='useful')list.sort((a,b)=>data.selection.indexOf(a.id)-data.selection.indexOf(b.id));
 const previous=view.querySelector('.shelf-filters');
 const left=previous?.querySelector('.shelf-tabs')?.scrollLeft||0;
 const y=previous?.getBoundingClientRect().top;
 const open=new Set([...view.querySelectorAll('.file-info[open]')].map(e=>e.closest('article').dataset.item));
 view.innerHTML=`<header class="library-head"><h1>${L('资料库 ','Library ')}<span>${files.length} ${L('份','')}</span></h1>${foldersButton()}${imports()}</header>
 <p class="muted">${L('只展示筛选出的研究资料。只把已选文件夹中的论文算作已读。论文观点不会算作你的立场。','Only selected research materials appear here. Papers in selected folders count as read. Authors’ claims are kept separate from your views.')}</p>
 <div class="status" role="status">${statusLine()}</div>
 <section class="shelf-filters"><div class="filter-line shelf-tabs" role="group" aria-label="${L("筛选资料","Filter materials")}">${[...Object.entries(groups),...topics].map(tab).join('')}</div>
 <p role="status"><strong>${esc(groups[shelfSpace]||topics.get(shelfSpace))} · ${list.length} ${L('份','')}</strong>　${help}</p></section>
 <section class="rows shelf-rows">${list.map(m=>shelfRow(m,shelfSpace==='useful'?picks.get(m.id):null)).join('')||`<div class="empty">${shelfSpace==='useful'?(data.matching?L('正在对照研究问题和论文内容…','Comparing papers with your questions…'):L('当前方向还没有合适的馆藏论文。','No papers in your library match this area yet.')):files.length?L('暂时没有匹配的研究资料。','No matching materials.'):data.folderBusy||data.busy?L('正在整理研究方向…','Identifying research areas…'):selectedFolders().length?L('这些文件夹还没有入选资料。查看已选文件夹，检查跳过或失败的项目。','Nothing selected yet. Check your folders for skipped files or scan errors.'):L('选一个文件夹，或放入论文和研究笔记。我会筛选研究资料，按内容归类。','Choose a folder or add papers and notes. I’ll pick out research materials and group them by topic.')}</div>`}</section>`;
 const strip=view.querySelector('.shelf-tabs');
 strip.scrollLeft=left;
 const chosenTab=strip.querySelector('[aria-pressed=true]');
 const box=strip.getBoundingClientRect(),tabBox=chosenTab.getBoundingClientRect();
 if(tabBox.right>box.right)strip.scrollLeft+=tabBox.right-box.right;
 if(tabBox.left<box.left)strip.scrollLeft-=box.left-tabBox.left;
 strip.addEventListener('wheel',e=>{if(!e.deltaX&&strip.scrollWidth>strip.clientWidth){const x=strip.scrollLeft;strip.scrollLeft+=e.deltaY;if(x!==strip.scrollLeft)e.preventDefault()}},{passive:false});
 view.querySelectorAll('.file-info').forEach(e=>{if(open.has(e.closest('article').dataset.item))e.open=true});
 if(y!=null&&y<0)window.scrollBy(0,view.querySelector('.shelf-filters').getBoundingClientRect().top-y);
}
function cardDate(c){
 if(!c.timeBasis)return '';
 if(c.occurrence==null)return L(' · 日期未知',' · Unknown date');
 const date=new Date((c.occurrence+978307200)*1000);
 return ' · '+date.toLocaleDateString(L('zh-CN','en'),c.timeBasis==='写作日期'?{timeZone:'UTC'}:{})+' · '+esc(labelFor(c.timeBasis));
}
function memory(){
 const cards=data.library.cards.filter(c=>c.space===currentSpace());
 const long=data.library.durable.filter(c=>c.space===currentSpace()&&c.status!=='inactive');
 const expanded=new Set([...view.querySelectorAll('details[open][data-key]')].map(el=>el.dataset.key));
 const open=k=>expanded.has(k)?' open':'';
 function item(c,lead=false){
  const date=cardDate(c).replace(/^ · /,'');
  const evidence=(c.evidence||[]).map(e=>{
   const m=data.library.materials.find(m=>m.id===e.materialID);
   if(!m)return '';
   const line=m.original.slice(0,e.utf16Offset).split('\n').length;
   return `${c.formation?`<blockquote>${esc(e.quote)}</blockquote>`:""}<p class="meta">${esc(m.relativePath||m.source||L('原件','Original'))} · ${L('第 ','line ')}${line} ${L('行','')}</p>`;
  }).join('');
  if(long.includes(c)){
   const key='sources-'+c.id;
   const sources=[...new Set(c.sources)].map(id=>{
    const m=data.library.materials.find(x=>x.id===id);
    if(!m)return '';
    const quotes=(c.evidence||[]).filter(e=>e.materialID===id).map(e=>{
     const line=m.original.slice(0,e.utf16Offset).split('\n').length;
     return `<blockquote>${esc(e.quote)}<div class="meta">${L('第 ','Line ')}${line} ${L('行','')}</div></blockquote>`;
    }).join('');
    return `<div><button class="small" data-action="material" data-id="${esc(id)}">${esc(m.relativePath||m.title||m.source||L('原件','Original'))}</button>${quotes}</div>`;
   }).join('');
   return `<details class="memory-item" data-key="${esc(c.id)}"${open(c.id)}>
    <summary>${c.status==='active'?'':L('候选 · ','Candidate · ')}${esc(c.topic)}</summary>
    <p>${esc(c.body)}</p>
    ${c.use&&c.use!==c.body?`<p class="meta">${esc(c.use)}</p>`:''}
    <p class="meta">${esc(labelFor(c.formation))}</p>
    <details class="memory-sources" data-key="${esc(key)}"${open(key)}><summary>${L('查看出处','View source')}</summary>
    ${sources||L('<p class="meta">暂时找不到原件。</p>','<p class="meta">Source unavailable.</p>')}</details>${button('deactivate',L('停用','Disable'),c.id)}</details>`;
  }
  const actions=c.sources.map((id,i)=>`<button class="small" data-action="material" data-id="${esc(id)}">${L('查看出处','View source')}${c.sources.length>1?' '+(i+1):''}</button>`).join('');
  const label=c.status&&c.status!=='active'?L('候选 · ','Candidate · '):'';
  return `<details class="memory-item" data-key="${esc(c.id)}"${open(c.id)}><summary>${lead?L('原话与出处','Original wording and sources'):label+esc(c.topic)}</summary>
  ${lead?`<blockquote>${esc(c.body)}</blockquote>`:`<p>${esc(c.body)}</p>`}
  ${date?`<p class="meta">${date}</p>`:''}
  ${!lead&&c.use&&c.use!==c.body?`<p class="meta">${L('选文时关注　','What I’ll look for · ')}${esc(c.use)}</p>`:''}
  ${c.formation?`<p class="meta">${esc(labelFor(c.formation))}</p>`:''}
  ${evidence}<div class="actions">${actions}<button class="small" data-action="deactivate" data-id="${esc(c.id)}">${L('停用','Disable')}</button></div></details>`;
 }
 const leads=(data.leadIDs||[]).map(id=>cards.find(c=>c.id===id)).filter(Boolean);
 const rest=cards.filter(c=>!leads.includes(c)),key='more-'+currentSpace();
 function thread(c){
  const cue=c.use&&c.use!==c.body?c.use.trim():'';
  return `<article class="recent-focus"><h3>${esc(c.topic)}</h3>
   <p class="takeaway">${esc(c.body)}</p>
   ${cue?`<p class="reading-cue"><strong>${L('找论文时，我会关注','What I’ll look for')}</strong>　${esc(cue)}</p>`:''}
   ${item(c,true)}</article>`;
 }
 view.innerHTML=`<header class="library-head"><h1>${L('研究记忆','Research memory')}</h1>${scopeControls()}${button("ask",L("继续聊聊","Continue chat"))}</header>
 <section class="memory compact-memory"><article class="overview"><h2>${L('我对你研究的理解','How I understand your research')}</h2>
 <div class="meta" role="status">${data.overviewBusy?L('正在结合已有线索梳理…','Connecting your research notes…'):data.overviewError?esc(data.overviewError)+button('overview',L('重试','Retry')):data.synthesized?L('根据已授权的研究记录和资料线索整理','Based on the records and materials you’ve shared'):L('本机记录','Local records')}</div>
 ${paragraphs(data.overview,'')}</article><h2>${L('最近在关注的问题','Recent questions')}</h2>
 ${leads.map(thread).join('')||`<div class="empty">${L('有明确出处的研究进展会自动出现在这里。论文和实验输出不会直接当成你的判断。','Research updates with a clear source appear here. Paper claims and experiment outputs won’t be treated as your own conclusions.')}<br>${button("ask",L("回到对话","Back to chat"))}</div>`}
 ${rest.length?`<details class="more-memory" data-key="${esc(key)}"${open(key)}><summary>${L('其他短期记忆 · ','More recent memories · ')}${rest.length} ${L('条','')}</summary>${rest.map(c=>item(c)).join('')}</details>`:''}
 <h2>${L('长期方向','Long-term interests')}</h2>${long.length?long.map(c=>item(c)).join(''):L('<span class="meta">明确提出长期方向，或在不同时间反复表达同一取舍后，才会在这里显示。</span>','<span class="meta">These appear when you name a long-term interest or make the same choice on different occasions.</span>')}</section>`;
}
function usageInfo(){
 const u=data.usage||{};
 const n=k=>Number(u[k]||0).toLocaleString(L('zh-CN','en'));
 return `<details class="usage-info"><summary>DeepSeek ${L('用量 · ','usage · ')}${n('requests')} ${L('次请求','requests')}</summary><p>${L('输入 ','Input ')}${n('input')} tokens　${L('输出 ','Output ')}${n('output')} tokens</p><p>${L('本机自启用统计起累计，含导入、对话和推荐。共 ','Totals on this Mac include imports, chat and recommendations. Usage reported for ')}${n('reported')} ${L('次返回用量，','requests. Failures · ')}${n('failed')} ${L('次请求失败。费用以服务商账单为准。','Check your provider’s bill for charges.')}</p></details>`;
}
function loop(){
 const opened=new Set([...view.querySelectorAll(".journal details[open][data-key]")].map(x=>x.dataset.key)), keep=!!view.querySelector(".journal");
 const notes=(data.library.journals||[]).filter(n=>n.sources.length&&(!journalTarget||n.id===journalTarget)).sort((a,b)=>b.date-a.date);
 function entry(n,i){
  const p=n.sources[0],r=n.selection,when=new Date((n.date+978307200)*1000).toLocaleString(L('zh-CN','en'),{dateStyle:'medium',timeStyle:'short'});
  const topic=data.library.spaces.find(s=>s.id===n.space)?.name||'';
  const weights=r?interestWeights(r,r.alpha):'';
  const extra=r?r.recent.filter(x=>x!==n.question):[];
  const detail=r?`<p class="meta">${weights}　${esc(labelFor(r.coverage))}</p>
   ${extra.length?`<p>${L('同时考虑了','Also considered ')}${esc(extra.join(L('、',', ')))}${L('。','.')}</p>`:''}`:'';
  return `<details class="note-card" data-key="journal-${esc(n.id)}" ${(keep?opened.has('journal-'+n.id):i===0)?'open':''}>
   <summary><span class="meta">${esc(when)} · ${esc(topic)} ${esc(n.disposition==="主动推荐"?L("主动推荐","Suggested for you"):"")} ${esc(r?.adjustment||'')}</span>
   <strong>${esc(p.title)}</strong></summary>
   ${n.question?`<p>${L('当时的问题 · ','Your question · ')}${esc(n.question)}</p>`:""}<div class="decision">${paragraphs((r&&data.run?.id===r.runID&&data.pickID===r.paperID&&data.run.space===n.space&&journalFor(data.run,data.run.papers[0])?.id===n.id&&data.run.papers[0]?.explanationVersion!==data.noteVersion)?(data.noteStatus||L('回到主页可以生成这篇论文的推荐理由。','Go to Home to request an explanation for this pick.')):n.summary,p.title)}</div>
   <details data-key="refs-${esc(n.id)}" ${(keep?opened.has("refs-"+n.id):journalTarget===n.id)?"open":""}><summary>${L('查看选文依据与原文','Evidence and source passages')}</summary>${detail}
   ${r?.lasting.length&&r.long!=null&&r.alpha<1?`<p class="meta">${L('长期兴趣 · ','Long-term interests · ')}${esc(r.lasting.join(L('、',', ')))}</p>`:''}
   ${r?.comparison?`<p class="meta">${esc(r.comparison)}</p>`:""}
   ${r?.limits&&!n.summary.includes(r.limits)?`<p class="meta">${esc(r.limits)}</p>`:''}
   ${n.sources.map(s=>`<p class="meta">${esc(labelFor(s.locator))}</p>${s.quote?`<blockquote>${esc(s.quote)}</blockquote>`:''}`).join('')}
   ${/^https?:/i.test(p.url)?`<a href="${esc(p.url)}">${L('打开论文 ↗','Open paper ↗')}</a>`:''}</details></details>`;
 }
 view.innerHTML=title(L('推荐手记','Reading journal'),L('回看每次推荐时的问题、选文理由与论文出处。','Revisit your questions, the reasons behind each pick and the original passages.'))+
 `<div class="journal-tools">${journalTarget?button('allNotes',L('全部手记','All entries')):''}${button('ask',L('回到对话','Back to chat'))}${button('discover',L('找一篇论文','Find a paper'),'','chip')}${button('proactive',data.library.proactive?L('暂停主动推荐','Pause suggestions'):L('开启主动推荐','Enable suggestions'))}</div><section class="journal">${notes.map(entry).join('')||(journalTarget?L('<div class="empty">暂时没有这篇论文的选文依据。可以回到对话查看论文来源。</div>','<div class="empty">No journal entry for this paper yet. Check the source in chat.</div>'):L('<div class="empty">还没有推荐。发现和你的研究有关的论文时，我会把选文理由和原文放在这里。</div>','<div class="empty">No recommendations yet. When I find a paper for you, I’ll keep the reasons and sources here.</div>'))}</section>`+usageInfo();
}


function render(){
 if(!data)return;
 if(view.dataset.saveFailure&&!data.saveFailed){
  delete view.dataset.saveFailure;
  if($('#draft'))draft=$('#draft').value;
  view.innerHTML='';
  $('#home-settings').disabled=false;
 }
 if(data.saveFailed)view.dataset.saveFailure='true';
 document.querySelectorAll('nav button').forEach((b,i)=>{b.title=b.textContent+' · ⌘'+(i+1);if(b.dataset.page===page)b.setAttribute('aria-current','page');else b.removeAttribute('aria-current')});
 if(data.loadFailed){
  document.querySelectorAll('nav button,#home-settings').forEach(b=>b.disabled=true);
  view.innerHTML=`<section class="empty" role="alert"><h1>${L('资料库暂时打不开','Couldn’t open your library')}</h1><p>${L('为了保护原有资料，已暂停导入和写入。请在 Finder 中检查资料库和备份，确认有读取权限后重新打开 Paper-Aid。','Imports and writes are paused to protect your files. Check your library, backups and read permissions in Finder, then reopen Paper-Aid.')}</p>${button('revealLibrary',L('在 Finder 中查看资料库','Show library in Finder'),'','chip')}</section>`;
  return;
 }
 if(page==='home'){if(!$('#composer')){home();dropping()}updateHome()}
 else {
  const active=document.activeElement.dataset;
  if(page==='shelf')shelf();else if(page==='memory')memory();else loop();
  if(page!=='shelf'&&statusLine())view.insertAdjacentHTML('afterbegin',`<div class="status" role="status">${statusLine()}</div>`);
  if(active.action)[...view.querySelectorAll('[data-action]')].find(b=>b.dataset.action===active.action&&b.dataset.id===active.id)?.focus({preventScroll:true});
 }
 if(dialogKind==='folders'&&modal.open)showFolders();
 updateFindDialog();
 document.querySelectorAll('[data-action]').forEach(b=>{
  if(['explain','contrast','expand','saveWeight','feedback','declinePaper','downloadPaper','deactivate','retrySearch','retryAnalysis','retryLink','proactive'].includes(b.dataset.action))b.disabled=data.busy||waiting;
  if(b.dataset.action==="downloadPaper"&&!$("#destination")?.value)b.disabled=true;
  if(data.saveFailed&&!['close','retrySave','revealLibrary','ask'].includes(b.dataset.action))b.disabled=true;
 });
 if($('#workspace'))$('#workspace').disabled=data.busy;
}
window.receiveNative=packet=>{
 const languageChanged=data?.english!==packet.english;
 data=packet;
 if(languageChanged){
  if($('#draft'))draft=$('#draft').value;
  view.replaceChildren();
  document.documentElement.lang=L('zh-CN','en');
  document.title=L('Paper-Aid · 研究工作台','Paper-Aid · Research companion');
  const labels=L(['主页','资料库','研究记忆','推荐手记'],['Home','Library','Memory','Journal']);
  document.querySelectorAll('nav button').forEach((button,i)=>button.textContent=labels[i]);
  $('nav').setAttribute('aria-label',L('工作台','Workspace'));
  $('#home-settings').setAttribute('aria-label',$('#home-settings').title=L('设置','Settings'));
  $('.close').setAttribute('aria-label',L('关闭','Close'));
 }
 if(pending&&!data.saveFailed&&data.accepted===pending.id){
  if(draft===pending.raw){draft='';if($('#draft'))$('#draft').value=''}
  pending=null;
 }else if(data.saveFailed&&pending?.id!==data.accepted)pending=null;
 render();
};
const scrollPage={};
function go(next,target=null){
 if(!data||data.loadFailed)return;
 if(modal.open)modal.close();
 if(next!==page||journalTarget!==target){
  journalTarget=target;
  if($('#draft')){draft=$('#draft').value;const c=$('#conversation');scrollChat=c.scrollHeight-c.scrollTop-c.clientHeight<60?null:c.scrollTop}
  scrollPage[page]=scrollY;
  page=next;if(next==='memory')post('overview');view.innerHTML='';render();window.scrollTo(0,journalTarget?0:scrollPage[page]||0);
 }
}
document.querySelectorAll('nav button').forEach(b=>b.onclick=()=>go(b.dataset.page));
$('.brand').onclick=e=>{e.preventDefault();go('home')};
function toast(text){
 const el=$('#toast');el.textContent=text;el.classList.add('on');
 clearTimeout(lastToast);lastToast=setTimeout(()=>el.classList.remove('on'),3800);
}
function showDialog(kind,title,body,foot){
 dialogKind=kind;
 $('#modal-title').textContent=title;
 patch($('#modal-body'),body);
 patch($('#modal-foot'),foot);
 if(!modal.open)modal.showModal();
}
modal.onclose=()=>{if(modal.open)return;dialogKind='';$('#modal-body')._html=null;$('#modal-form').onsubmit=null};
function showEditor(){
 showDialog('link',L('保存链接','Save link'),L('<label class="field">论文或资料链接<input name="text" type="url" autofocus required placeholder="https://…" autocomplete="off"></label><p class="meta">DOI、arXiv 和 OpenAlex 链接会通过公开索引核对题目。普通网页仅保存网址。</p><p role="alert" id="invalid"></p>','<label class="field">Paper or resource URL<input name="text" type="url" autofocus required placeholder="https://…" autocomplete="off"></label><p class="meta">DOI, arXiv and OpenAlex links are checked against public indexes. For other sites, only the URL is saved.</p><p role="alert" id="invalid"></p>'),button('close',L('取消','Cancel'))+L('<button class="primary">保存</button>','<button class="primary">Save</button>'));
 $('#modal-form').onsubmit=e=>{
  e.preventDefault();const text=e.target.elements.text.value.trim();
  try{if(!['http:','https:'].includes(new URL(text).protocol))throw Error()}
  catch{$('#invalid').textContent=L('请填写完整的 http 或 https 网址。','Enter a complete http or https URL.');return}
  post('link',{text});modal.close();
 };
}
function ask(text=''){
 go('home');const input=$('#draft');if(!input)return;
 if(text&&!input.value.trim()){input.value=text;input.oninput()}
 else if(text&&input.value.trim())toast(L('已保留你原来的草稿。','Your previous draft is safe.'));
 input.focus();input.setSelectionRange(input.value.length,input.value.length);
}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-action]');if(!b||b.disabled)return;
 const a=b.dataset.action,id=b.dataset.id||'';
 switch(a){
  case 'downloadPaper':if($('#destination')?.value)request(a,{id,folderID:$('#destination').value,runID:data.run.id});break;
  case 'declinePaper':reconsider.delete(data.run.id);post(a,{id,runID:data.run.id});break;
  case 'offerAgain':reconsider.add(data.run.id);render();break;
  case 'whyPaper':post('whyPaper',{id,runID:data.run?.id});break;
  case 'journal':go('loop',id||'missing-journal');break;
  case 'allNotes':go('loop');window.scrollTo(0,0);break;
  case 'viewShelf':shelfSpace='all';go('shelf');render();window.scrollTo(0,0);break;
  case 'filter':shelfSpace=id;shelf();view.querySelector('[aria-pressed=true]').focus({preventScroll:true});break;
  case 'showMemory':if(id&&!data.busy)post('space',{id});go('memory');break;
  case 'ask':ask();break;
  case 'restore':ask(data.library.chats.find(c=>c.id===id)?.text);break;
  case 'example':ask(L('帮我找论文，主题是','Find papers on '));break;
  case 'idea':ask(L('我下一步想','My next step is to '));break;
  case 'folders':showFolders();break;
  case 'saveLink':showEditor();break;
  case 'close':modal.close();break;
  case 'folder':if(modal.open)modal.close();post('folder');break;
  case 'discover':{
   if(data.busy||waiting||pending){toast(L('正在处理其他任务，稍后可以再找。','Wait for the current task to finish before searching.'));break}
   go('home');
   const last=data.library.chats.slice().reverse().find(c=>c.role==='user');
   if(draft.trim()||(!data.run&&!data.library.cards.length&&!data.library.durable.some(c=>c.status==='active')&&!data.library.materials.some(m=>m.assessment)&&!data.library.journals?.length)){
    ask();
    const prompt=draft.trim()||last?.text||'';
    if(prompt&&!/^(Find papers on|My next step is to|找一篇|推荐最值得读的一篇|找论文|帮我找论文，主题是|我下一步想)$/.test(prompt)){
     showDialog('find',L('围绕这个问题找论文？','Find papers about this question?'),`<p class="preview">${esc(prompt)}</p><p class="meta">${L('我会从问题中提取检索词，向公开论文数据库查询。','I’ll extract search terms from your question and send them to public paper indexes.')}</p><p id="find-state" role="status"></p>`,button('close',L('再想想','Cancel'))+button('confirmFind',L('开始查找','Start search'),'','primary'));
     $('#modal-form').onsubmit=e=>e.preventDefault();
     updateFindDialog();
     $('#modal-foot [data-action=confirmFind]').onclick=()=>{
      if(!modal.open||dialogKind!=='find')return;
      if(request('send',{text:/找论文|^find (a paper|papers)\b/i.test(prompt)?prompt:L('找论文：','Find papers on ')+prompt}))modal.close();
      else updateFindDialog();
     };
    }else{
     if(!draft.trim())ask(L('帮我找论文，主题是','Find papers on '));toast(L('补上你想研究的主题，按回车开始查找。','Add a topic and press Return to search.'));
    }
   }else request('discover');
   break;
  }
  case 'confirmFind':break;
  case 'deactivate':showDialog('deactivate',L('停用这条记忆？','Disable this memory?'),L('<p>它将不再用于选文。原始资料仍会保留。</p>','<p>It will no longer guide recommendations. Your source materials will stay in the library.</p>'),button('close',L('取消','Cancel'))+button('confirmDisable',L('确认停用','Disable'),id,'primary'));break;
  case 'confirmDisable':modal.close();post('deactivate',{id});break;
  case 'proactive':post(a,{enabled:!data.library.proactive});break;
  case 'retryAnalysis':case 'retrySearch':case 'retryLink':case 'expand':request(a);break;
  default:post(a,{id,page:Number(b.dataset.page||0)});
 }
});
document.addEventListener('change',e=>{if(e.target.id==='destination'){destinations.set(data.run.id+data.pickID,e.target.value);render();$('#destination')?.focus()}if(e.target.id==='workspace')post('space',{id:e.target.value})});
document.addEventListener('keydown',e=>{
 if(e.isComposing||modal.open||!data||data.loadFailed||data.saveFailed)return;
 if(e.metaKey&&/^[1-4]$/.test(e.key)){e.preventDefault();go(['home','shelf','memory','loop'][Number(e.key)-1])}
 else if(e.metaKey&&e.key.toLowerCase()==='l'){e.preventDefault();ask()}
 else if(e.metaKey&&e.key===','){e.preventDefault();post('settings')}
});
post('ready');

