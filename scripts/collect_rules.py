import html,json,re,urllib.request,time
from pathlib import Path
from html.parser import HTMLParser
ROOT=Path(__file__).resolve().parents[1]
class Links(HTMLParser):
 def __init__(self):super().__init__();self.items=[];self.url=None;self.text=[]
 def handle_starttag(self,tag,attrs):
  if tag=='a':self.url=dict(attrs).get('href');self.text=[]
 def handle_data(self,data):
  if self.url:self.text.append(data)
 def handle_endtag(self,tag):
  if tag=='a' and self.url:self.items.append((self.url,''.join(self.text)));self.url=None
class Text(HTMLParser):
 def __init__(self):super().__init__();self.text=[]
 def handle_starttag(self,tag,attrs):
  if tag in ['br','p','li','div','h2','h3']:self.text.append('\n')
 def handle_endtag(self,tag):
  if tag in ['p','li','div','b','h2','h3']:self.text.append('\n')
 def handle_data(self,data):self.text.append(data)
def clean(value):
 p=Text();p.feed(value);s=''.join(p.text)
 s=s.translate(str.maketrans({'\xa0':' ','\u202f':' ','\u2009':' ','\u200b':'','—':'-','–':'-'}))
 return re.sub(r'\n{3,}','\n\n',re.sub(r' *\n *','\n',re.sub(r'[ \t]+',' ',s))).strip()
def get(url):
 with urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'Binder-by-Hatiksu/0.13.0'}),timeout=30) as r:return r.read().decode('utf-8')
def norm(s):return re.sub('[^a-zа-я0-9]','',s.lower().replace('ё','е'))
if __name__=='__main__':
 links=Links();links.feed(get('https://majestic.wiki/catalog/rules'))
 catalog=json.loads((ROOT/'rules/catalog.json').read_text(encoding='utf-8'))
 metadata=[]
 for topic in catalog:
  wanted=norm(topic['title']);candidates=[(u,t) for u,t in links.items if u.startswith('/rules/') and norm(t).startswith(wanted)]
  if not candidates:raise RuntimeError('Не найден раздел: '+topic['title'])
  url='https://majestic.wiki'+min(candidates,key=lambda a:len(norm(a[1])))[0]
  page=get(url)
  sections=re.findall(r'<section\b[^>]*id="rule-[^"]+"[^>]*>(.*?)</section>',page,re.S)
  if not sections:raise RuntimeError('Нет пунктов: '+url)
  text='\n\n'.join(clean(s) for s in sections)
  note=re.search(r'<p class="portal-note">(.*?)</p>',page,re.S)
  edition=clean(note[1]) if note else 'Дата редакции не указана'
  (ROOT/'rules'/f"{topic['id']}.txt").write_text(text+'\n',encoding='utf-8')
  topic['mirror']=url
  metadata.append({'id':topic['id'],'source':url,'edition':edition,'retrieved':'29.11.2026','verified_official':False,'sections':len(sections)})
  print(topic['id'],len(sections),len(text),flush=True)
  time.sleep(.15)
 (ROOT/'rules/sources.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2),encoding='utf-8')
 (ROOT/'rules/catalog.json').write_text(json.dumps(catalog,ensure_ascii=False,indent=2),encoding='utf-8')
