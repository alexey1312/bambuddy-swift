"""Renders the drawings of the design prototype to pictures for the demo server and the app."""
import base64,io,sys,pathlib
from playwright.sync_api import sync_playwright
from PIL import Image
src,repo=sys.argv[1],pathlib.Path(sys.argv[2])
C={'vase':'#22B69E','stand':'#E9E6DC','tray':'#4281DC','gear':'#F3CA45','box':'#FF853D','planter':'#4281DC','lamp':'#DD5057'}
out={}
with sync_playwright() as p:
    b=p.chromium.launch(channel='chrome'); pg=b.new_page(viewport={'width':1600,'height':1000}); pg.goto('file://'+src); pg.wait_for_timeout(1000)
    def shot(expr,w,h):
        pg.evaluate("""([e,w,h])=>{document.body.innerHTML='<div id=x style="width:'+w+'px;height:'+h+'px;color:#22B69E">'+eval(e)+'</div>';document.documentElement.style.background='transparent';document.body.style.cssText='margin:0;background:transparent;display:block';const s=document.querySelector('#x svg');s.style.cssText='width:'+w+'px;height:'+h+'px;display:block;position:static;transform:none;filter:none'}""",[expr,w,h])
        return Image.open(io.BytesIO(pg.locator('#x').screenshot(omit_background=True)))
    pg.add_script_tag(content="window.__k=1")
    for k,c in C.items():
        kind='planter' if k=='planter' else k
        im=shot(f"svg('m','-5 -5 210 230','x',object('{kind}','{c}',1))",420,460); im.thumbnail((336,368))
        f=io.BytesIO(); im.quantize(192,method=Image.Quantize.FASTOCTREE).save(f,'PNG',optimize=True); out['model_'+k]=f.getvalue()
    for name,k,l in [('empty',None,0),('open',None,0),('vase20','vase',.2),('vase46','vase',.46),('vase70','vase',.7),('vase90','vase',.9),('vase100','vase',1),('box62','box',.62),('box100','box',1)]:
        job='null' if k is None else f"{{kind:'{k}',c:'{C[k]}',name:'x'}}"
        im=shot(f"cam({job},{l},true,{str(name=='open').lower()})",960,523).convert('RGB').resize((800,436))
        f=io.BytesIO(); im.save(f,'JPEG',quality=78,optimize=True); out['camera_'+name]=f.getvalue()
    A=repo/'Sources/LayerbayUI/Resources/Module.xcassets'; A.mkdir(parents=True,exist_ok=True)
    (A/'Contents.json').write_text('{"info":{"author":"xcode","version":1}}\n')
    for n,e in [('PrinterOpen','machine(true)'),('PrinterClosed','machine(false)')]:
        im=shot(e,408,384); d=A/f'{n}.imageset'; d.mkdir(exist_ok=True); im.quantize(256,method=Image.Quantize.FASTOCTREE).save(d/f'{n}.png',optimize=True)
        (d/'Contents.json').write_text('{"images":[{"filename":"%s.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}\n'%n)
    b.close()
L=['// Made by `scripts/render_demo.py` from the drawings of the design prototype. Do not edit.','',
'/// The pictures as text: a resource bundle is not available in the same way on each platform.','enum DemoPictureData {']
for k,v in out.items(): L.append(f'    static let {k.replace("_","")} = "{base64.b64encode(v).decode()}"'); print(k,len(v))
L.append('}')
(repo/'Sources/BambuddyDemo/DemoPictureData.swift').write_text('\n'.join(L)+'\n')
