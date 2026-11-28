from pathlib import Path
import struct, hashlib, zipfile, json
src=Path('/workspace/attachments/d80ead17-9285-4e8d-a1f4-335ebafc84f4/itemtooltip_eng.bmd')
out=Path('/workspace/outputs/AternixTierJewels/TOOLTIP_FIX_01');out.mkdir(parents=True,exist_ok=True)
b=src.read_bytes();size=124;key=bytes([252,207,171])
def xor(r):return bytes(v^key[i%3] for i,v in enumerate(r))
def checksum(payload):
 k=0xe2f1;a=k<<9
 for n in range(0,len(payload)-3,4):
  v=struct.unpack_from('<I',payload,n)[0]
  a=(a^v) if (n//4+k)%2==0 else (a+v)&0xffffffff
  if n%16==0:a^=((a+k)&0xffffffff)>>((n//4)%8+1)
 return a
assert len(b)==8192*size+4
assert checksum(b[:-4])==struct.unpack_from('<I',b,len(b)-4)[0]
rs=[xor(b[n*size:(n+1)*size]) for n in range(8192)]
old=[r for r in rs if struct.unpack_from('<HH',r)==(14,248)];assert len(old)==1
names={253:'Jewel of Excellent B',254:'Jewel of Excellent A',255:'Jewel of Excellent S',256:'Jewel of Excellent X',257:'Jewel of Excellent Wings',258:'Jewel of Excellent Weapon B',259:'Jewel of Excellent Weapon A',261:'Jewel of Excellent Weapon S',262:'Jewel of Excellent Weapon X'}
new=bytearray(b[:-4]);changed=[]
for slot,(typ,name) in enumerate(names.items(),1000):
 assert not any(rs[slot]);assert not any(struct.unpack_from('<HH',r)==(14,typ) for r in rs)
 r=bytearray(old[0]);struct.pack_into('<HH',r,0,14,typ);r[4:68]=name.encode().ljust(64,b'\0');assert r[68:]==old[0][68:]
 new[slot*size:(slot+1)*size]=xor(r);changed.append(slot)
new+=struct.pack('<I',checksum(new))
assert len(new)==len(b)
assert [i for i in range(8192) if b[i*size:(i+1)*size]!=new[i*size:(i+1)*size]]==changed
for slot,(typ,name) in zip(changed,names.items()):
 r=xor(new[slot*size:(slot+1)*size]);assert struct.unpack_from('<HH',r)==(14,typ);assert r[4:68].split(b'\0')[0].decode()==name
assert checksum(new[:-4])==struct.unpack_from('<I',new,len(new)-4)[0]
(out/'itemtooltip_eng.bmd').write_bytes(new)
readme='''OPRAVA TOOLTIPU NOVYCH TIER JEWELU - TEST 01\n\nNa DOMACIM PC:\n1. Uplne zavri hru.\n2. Ve slozce hry otevri Data\\Local\\Eng.\n3. Puvodni itemtooltip_eng.bmd prejmenuj na itemtooltip_eng.bmd.bak.\n4. Z tohoto balicku zkopiruj itemtooltip_eng.bmd do Data\\Local\\Eng.\n5. Spust hru primo pres main.exe a zkontroluj Jewel of Excellent B.\n\nSoubor ItemTooltip.bmd nemen. Server ani main.premium se touto opravou nemeni.\nNavrat: zavri hru, odstran novy soubor a vrat zalohovanemu souboru puvodni nazev.\n\nPridano 9 zaznamu podle funkcniho puvodniho Excellent jewelu.\nPuvodnich 8192 pozic zachovano, zmeneno pouze 9 prazdnych zaznamu\na prepocitan kontrolni soucet. Overeno offline; overeni ve hre probiha.\n'''
(out/'CTI-ME.txt').write_text(readme,encoding='utf-8-sig')
report={'source_sha256':hashlib.sha256(b).hexdigest(),'output_sha256':hashlib.sha256(new).hexdigest(),'changed_records':changed,'new_items':names,'checksum_verified':True,'all_other_records_unchanged':True,'game_test':'pending'}
(out/'verification.json').write_text(json.dumps(report,indent=2)+'\n')
zip_path=out.parent/'AternixMU_Tier_Jewels_TOOLTIP_FIX_01.zip'
with zipfile.ZipFile(zip_path,'w',zipfile.ZIP_DEFLATED) as z:
 for p in out.iterdir():z.write(p,p.name)
print(json.dumps(report,indent=2));print(zip_path)
