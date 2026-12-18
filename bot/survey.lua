local s=game.surfaces[1]
local r={}
for _,e in pairs(s.find_entities_filtered{area={{-200,-200},{200,200}},type="resource"}) do
  local k=e.name r[k]=r[k] or {} local cx=math.floor(e.position.x/32) local cy=math.floor(e.position.y/32)
  local key=cx..","..cy local t=r[k][key] or {n=0,amt=0,sx=0,sy=0} t.n=t.n+1 t.amt=t.amt+e.amount t.sx=t.sx+e.position.x t.sy=t.sy+e.position.y r[k][key]=t
end
for k,v in pairs(r) do local out={} for key,t in pairs(v) do if t.n>30 then local x,y=t.sx/t.n,t.sy/t.n out[#out+1]={math.sqrt(x*x+y*y),string.format("(%.0f,%.0f) %dk",x,y,t.amt/1000)} end end
 table.sort(out,function(a,b) return a[1]<b[1] end) local t={} for i=1,math.min(3,#out) do t[#t+1]=out[i][2] end rcon.print(k..": "..table.concat(t," | ")) end
local best,bd for _,t in pairs(s.find_tiles_filtered{area={{-200,-200},{200,200}},name={"water"}}) do local d=t.position.x^2+t.position.y^2 if not bd or d<bd then bd=d best=t.position end end
rcon.print("water: "..serpent.line(best))
rcon.print("trees<40: "..s.count_entities_filtered{position={0,0},radius=40,type="tree"}.." rocks<40: "..s.count_entities_filtered{position={0,0},radius=40,type="simple-entity"})
