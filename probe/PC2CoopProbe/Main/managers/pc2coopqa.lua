-- Original MIT code. ACSE manager lifecycle for the actual park environment.
local global=_G
local Mutators=global.require("Environment.ModuleMutators")
local Manager=global.module(...,Mutators.Manager())

Manager.Init=function(self,properties,environment)
    self.environment=environment
    self.parkManager=environment:RequireInterface("Interfaces.IParkLoadSaveManager")
    self.qa=global.require("pc2coop.qa")
    self.diagnostic=global.require("pc2coop.diagnostic")
    self.live=global.require("pc2coop.live")
    self.live.Init(function(message) self.diagnostic.Write("[PC2CoopLive] " .. message) end)
    -- Park managers receive a fresh Lua module instance after frontend transition.
    -- The separate QA.IsOwnTestPark gate still requires this session's new testpark.
    self.live.AuthorizeNewPark()
    self.qa.Init(function(message) self.diagnostic.Write("[PC2CoopQA] " .. message) end)
    self.sync=global.require("pc2coop.sync")
    -- Labels at objects in the player's language (ADR-022); German if the module is missing.
    local okLang,lang=global.pcall(global.require,"pc2coop.lang")
    self.lang=okLang and global.type(lang)=="table" and lang or {World=function(text) return text end}
    self.session=global.require("pc2coop.session")
    self.sync.Init(function(message)
        -- Camera presence is frequent; it goes to the session only, not into the log.
        if global.string.sub(message,1,10)~="sync:pres|" and global.string.sub(message,1,9)~="sync:cmd|" then
            self.diagnostic.Write("[PC2CoopSync] " .. message)
        end
        global.pcall(self.session.OnSyncLine, message)
    end)
    self.session.SetContext("park")
    self.session.Init(function(message) self.diagnostic.Write("[PC2CoopSession] " .. message) end,
        self.diagnostic, self.sync, self.parkManager)
    self.labels=global.require("pc2coop.labels")
    self.labels.Init(function(message) self.diagnostic.Write("[PC2CoopLabels] " .. message) end)
    self.viz=global.require("pc2coop.viz")
    self.viz.Init(function(message) self.diagnostic.Write("[PC2CoopViz] " .. message) end)
    global.pcall(self.viz.Clear)
    self.labelFrames=0
    self.recorder=global.require("pc2coop.recorder")
    self.recorder.Init(function(message) self.diagnostic.Write("[PC2CoopRec] " .. message) end)
    self.menu=global.require("pc2coop.menu")
    self.menu.Init(function(message) self.diagnostic.Write("[PC2CoopMenu] " .. message) end,
        environment, self.session, self.sync, self.labels)
    self.ui=global.require("pc2coop.ui")
    self.ui.Init(function(message) self.diagnostic.Write("[PC2CoopUI] " .. message) end, self.session, self.sync, self.menu)
    -- F7: multiplayer window inside the HUD; F8: developer dialog.
    self.session.OnMenuKey=function() self.ui.Toggle() end
    self.session.OnDevKey=function() self.menu.Toggle() end
    -- Enter: chat input bottom left (the UI decides whether it opens).
    self.session.OnChatKey=function() self.ui.ChatKey() end
    self.diagnostic.Write("[PC2CoopQA] park-manager-init")
end

Manager.Advance=function(self,delta)
    -- Errors are written with their stack and only now and then (guard.lua, FEAT-222).
    local guard=self.session._guard
    guard.Call("qa.tick",self.qa.Tick,self.parkManager)
    guard.Call("live.tick",self.live.Tick,self.qa.IsOwnTestPark())
    guard.Call("sync.tick",self.sync.Tick)
    guard.Call("session.tick",self.session.Tick)
    guard.Call("ui.tick",self.ui.Tick)
    -- The other players in the park: name tag, ground marker, view wedge, ghost of what
    -- they hold, tint on what they edit. Eased every frame.
    guard.Call("presence",function()
        local view=self.session.View()
        local tags,remote,locked={}, {}, {}
        local colour=nil
        if view.role and self.menu.labelsEnabled then
            local placement=global.api.world.GetWorldAPIs().placement
            for _,p in global.pairs(view.players) do
                local act=global.tostring(p.act or "-")
                local joining=act=="-" or act=="laedt" or global.string.sub(act,1,4)=="holt"
                if p.sid~=view.me and (p.fx or p.x) and not joining then
                    local hold=p.hold
                    local at=hold and hold.items and hold.items[1]
                    -- Only the name in the player's colour (TP-14); what they do is in the
                    -- player bar's tooltip and in the window.
                    tags[#tags+1]={key=p.sid,name=p.name,activity="",color=p.color,
                        x=at and at.x or p.fx or p.x,y=(at and at.y or p.fy or p.y)+3,z=at and at.z or p.fz or p.z}
                    remote[#remote+1]=p
                    colour=colour==nil and p.color or "ffa94d"
                    for gid in global.string.gmatch(hold and hold.gids or "","[^,]+") do
                        local part=self.sync.LocalPart(gid)
                        if part and placement:PlacementPartExists(part) then locked[placement:PlacementIDToEntityID(part)]=true end
                    end
                end
            end
        end
        -- Pings: the player's name above each beacon, in the player's colour, one short word (owner's
        -- test 2026-11-22: "Name - hier!" wrapped and overlapped); marks close together stack their
        -- names. Kinds the player switched off in the window (shared.markHidden) are not drawn.
        local shared=global.require("pc2coop.shared")
        local hidden=shared.markHidden or {}
        local pings,names={}, {}
        for _,p in global.pairs(view.players or {}) do names[p.sid]=p end
        local okCam,camAt=global.pcall(function() return global.api.world.GetWorldAPIs().CameraModeManager:GetPosYPRZoom() end)
        local placed={}
        if view.role and not hidden.ping then
            for _,ping in global.ipairs(self.session.Pings()) do
                local who=names[ping.sid]
                if who then
                    -- A mark on an object: that object is outlined (viz.lua), the tag stands above it.
                    local lx,ly,lz=ping.x,ping.y+3,ping.z
                    if ping.gid then
                        local okE,entity=global.pcall(self.sync.GidToEntity,ping.gid)
                        ping.entity=okE and entity or nil
                        local okP,at=global.pcall(function() return global.api.transform.CalculateWorldPosition(ping.entity) end)
                        if ping.entity and okP and at then lx,ly,lz=at:GetX(),at:GetY()+3,at:GetZ() end
                    end
                    pings[#pings+1]=ping
                    local far=okCam and camAt and global.math.sqrt((lx-camAt:GetX())^2+(ly-camAt:GetY())^2+(lz-camAt:GetZ())^2) or 30
                    local step=1.2+0.035*far
                    for _,other in global.ipairs(placed) do
                        if (other.x-lx)^2+(other.z-lz)^2<(step*3)^2 and global.math.abs(other.y-ly)<step then ly=other.y+step end
                    end
                    placed[#placed+1]={x=lx,y=ly,z=lz}
                    tags[#tags+1]={key="ping:" .. ping.sid,name=who.name,activity="",color=who.color,x=lx,y=ly,z=lz}
                    colour=colour or who.color
                end
            end
        end
        -- Team board and park events: a quiet ring of dots each (the nearest 15 within 300 m); the
        -- text only while the mouse points at it, as the game's tooltip at the mouse (owner's test
        -- 2026-11-22: world labels stood over everything and wrapped oddly).
        local pointedBest=nil
        if view.role then
            local okRay,sx,sy,sz,dx,dy,dz=global.pcall(global.require("pc2coop.world").CursorRay)
            -- How close the mouse ray passes (in units of the allowed distance); nil when too far.
            local function pointed(x,y,z)
                if not okRay or not sx or not dx then return nil end
                local px,py,pz=x-sx,y-sy,z-sz
                local t=px*dx+py*dy+pz*dz
                if t<=0 then return nil end
                local qx,qy,qz=px-t*dx,py-t*dy,pz-t*dz
                local limit=3+0.04*t
                local q=(qx*qx+qy*qy+qz*qz)/(limit*limit)
                return q<=1 and q or nil
            end
            local function offer(q,title,sub)
                if q and (not pointedBest or q<pointedBest.q) then pointedBest={q=q,title=title,sub=sub} end
            end
            local cam=global.api.world.GetWorldAPIs().CameraModeManager
            local okC,camPos=global.pcall(function() return cam:GetPosYPRZoom() end)
            local near={}
            local words={area="Baugebiet",task="Aufgabe",comment="Kommentar",meet="Treffpunkt"}
            for _,item in global.ipairs(view.board or {}) do
                if item.x and item.x~=false and not (item.kind=="task" and item.done) and not hidden[item.kind] then
                    local d=okC and camPos and ((item.x-camPos:GetX())^2+(item.z-camPos:GetZ())^2) or 0
                    if d<90000 then near[#near+1]={d=d,item=item} end
                end
            end
            global.table.sort(near,function(a,b) return a.d<b.d end)
            for i=1,global.math.min(15,#near) do
                local item=near[i].item
                pings[#pings+1]={sid="board:" .. item.id,x=item.x,y=item.y,z=item.z,age=0,radius=item.kind=="area" and item.radius or nil}
                local what=words[item.kind] or "Vorschlag"
                if item.assignee and item.assignee~="" then what=what .. " · " .. item.assignee end
                offer(pointed(item.x,item.y,item.z),global.tostring(item.title or ""),what)
            end
            if not hidden.note then
                for i,e in global.ipairs(view.events or {}) do
                    pings[#pings+1]={sid="event:" .. i,x=e.x,y=e.y,z=e.z,age=e.age}
                    offer(pointed(e.x,e.y,e.z),self.lang.World(e.label or "Meldung"),"Meldung des Parks")
                end
            end
        end
        -- The UI shows it at the mouse (CoopLayer.js PointedTip); written only when it changes.
        local key=pointedBest and (pointedBest.title .. "|" .. pointedBest.sub) or nil
        if key~=self.pointedKey then
            self.pointedKey=key
            shared.pointed=pointedBest and {title=pointedBest.title,sub=pointedBest.sub} or nil
            shared.pointedSeq=(shared.pointedSeq or 0)+1
        end
        -- Author of what the local player selects or holds.
        self.authorFrames=(self.authorFrames or 0)+1
        if view.role and self.authorFrames%10==0 then
            local world=global.require("pc2coop.world")
            local part=world.SelectedPart()
            if not part then for held in global.pairs(self.sync.HeldParts()) do part=held; break end end
            local gid=part and self.sync.GidOfPart(part)
            local who=self.session.Attribution(gid)
            self.authorTag=nil
            if gid and who and (who.creator~="" or who.last~="") then
                local text
                if who.creator~="" and who.creator~="Park" then
                    text="Erstellt von " .. who.creator
                    if who.last~="" and who.last~=who.creator then text=text .. ", zuletzt " .. who.last end
                elseif who.last~="" and who.last~="Park" then
                    text="Zuletzt bearbeitet von " .. who.last
                end
                local placement=global.api.world.GetWorldAPIs().placement
                if text and placement:PlacementPartExists(part) then
                    local at=global.api.transform.CalculateWorldPosition(placement:PlacementIDToEntityID(part))
                    self.authorTag={key="author",name=self.lang.World(text),activity="",x=at:GetX(),y=at:GetY()+2.5,z=at:GetZ()}
                end
            end
        end
        if self.authorTag then tags[#tags+1]=self.authorTag end
        -- Refused changes (TP-16): a line at the object, which flashes in the other
        -- player's colour for the first two seconds.
        if view.role and self.session.Conflicts then
            for _,c in global.ipairs(self.session.Conflicts()) do
                local entity=self.sync.GidToEntity(c.gid)
                if entity then
                    local at=global.api.transform.CalculateWorldPosition(entity)
                    tags[#tags+1]={key="conflict:" .. c.gid,name=self.lang.World(c.text),activity="",color=c.color,x=at:GetX(),y=at:GetY()+4,z=at:GetZ()}
                    if c.age<0.4 then
                        locked[entity]=global.math.floor(c.age*20)%2==0 or nil
                        colour=c.color or "ff922b"
                    end
                end
            end
        end
        -- The log says what is still drawn after the filter changed (owner's test 2026-11-22: some
        -- marks could not be hidden; the requests alone did not say which kind).
        local hiddenKinds={}
        for kind in global.pairs(hidden) do hiddenKinds[#hiddenKinds+1]=global.tostring(kind) end
        global.table.sort(hiddenKinds)
        local hiddenKey=global.table.concat(hiddenKinds,",")
        if hiddenKey~=(self.hiddenKey or "") then
            self.hiddenKey=hiddenKey
            local counts={}
            for _,p in global.ipairs(pings) do
                local kind=global.string.match(global.tostring(p.sid),"^(%a+):") or "ping"
                counts[kind]=(counts[kind] or 0)+1
            end
            self.diagnostic.Write("[PC2CoopMarks] marks:filter|hidden=" .. hiddenKey .. "|ping=" .. (counts.ping or 0)
                .. "|board=" .. (counts.board or 0) .. "|event=" .. (counts.event or 0) .. "|tags=" .. #tags)
        end
        -- The mark's menu sits on its spot: no tags while it is open, they were drawn over its
        -- buttons (test copy 2026-12-03). They come back when it closes.
        local menuOpen=false
        global.pcall(function() menuOpen=self.session.Context and self.session.Context()~=nil end)
        self.labels.Show(menuOpen and {} or tags,delta)
        self.viz.Update(remote,locked,colour,delta,pings)
        -- Follow another player's camera until the player moves it.
        local target=self.session.Following()
        if target then
            local world=global.require("pc2coop.world")
            local p=names[target]
            if not p or not p.x or not view.role then
                self.session.SetFollow(nil)
            elseif world.PlayerMovesCamera() then
                self.session.SetFollow(nil)
                self.session.Notice("Du folgst " .. p.name .. " nicht mehr.")
            else
                local x,y,z,yaw,pitch=world.Camera()
                if x then
                    local k=1-global.math.exp(-(delta or 1/60)*5)
                    local turn=((p.yaw or yaw)-yaw+global.math.pi)%(2*global.math.pi)-global.math.pi
                    world.SetCamera(x+(p.x-x)*k,y+(p.y-y)*k,z+(p.z-z)*k,yaw+turn*k,pitch+((p.pitch or pitch)-pitch)*k)
                end
            end
        end
    end)
end

Manager.Shutdown=function(self)
    self.diagnostic.Write("[PC2CoopQA] park-manager-shutdown")
    self.parkManager=nil
    self.live.Stop()
    self.sync.Stop()
    global.pcall(self.labels.Clear)
    global.pcall(self.viz.Clear)
    global.pcall(self.menu.Shutdown)
    global.pcall(self.ui.Shutdown)
    -- Nothing of the game may outlive the park in the mod's modules: what is still held when
    -- Lua closes on quitting is freed after the game's systems are gone (the crash on quitting,
    -- Session.Release). The HUD hook's own Shutdown clears hud too, if the game calls it.
    global.pcall(self.session.Release)
    global.pcall(function() global.require("pc2coop.shared").hud = nil end)
end

Mutators.VerifyManagerModule(Manager)
