-- Pure progression rules; no game engine calls or persistent changes.
local P={}
local limits={[0]=75,[1]=100,[2]=125,[3]=150}
local bases={[0]=0,[1]=10000,[2]=20000,[3]=40000}
local function valid(gr,r)
 return type(gr)=='number' and gr%1==0 and limits[gr]~=nil
    and type(r)=='number' and r%1==0 and r>=0
end
function P.limit(gr) return limits[gr] end
function P.pointsPerReset(gr)
 if not limits[gr] then return nil end
 return gr==3 and 400 or 300
end
function P.budget(gr,r)
 if not valid(gr,r) or r>limits[gr] then return nil end
 return bases[gr]+P.pointsPerReset(gr)*r
end
function P.exp(gr)
 if not limits[gr] then return nil end
 return gr==3 and 450 or 300
end
function P.nextReset(gr,r)
 if not valid(gr,r) then return nil,'invalid' end
 if r>=limits[gr] then return nil,gr==3 and 'full' or 'grand reset required' end
 return {gr=gr,reset=r+1,points=P.budget(gr,r+1)}
end
function P.nextGrandReset(gr,r)
 if not valid(gr,r) or gr>=3 or r<limits[gr] then return nil end
 return {gr=gr+1,reset=0,points=bases[gr+1]}
end
return P
