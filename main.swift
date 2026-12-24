import Cocoa
import ServiceManagement
let prefs = UserDefaults.standard
let id = "com.tencent.xinWeChat"
func running(_ key:String)->NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier:key).first }
let predicate = #"process == "NotificationCenter" AND category == "application" AND (eventMessage BEGINSWITH "addAction: delivered for com.tencent.xinWeChat:" OR eventMessage BEGINSWITH "addAction: addDelivered for com.tencent.xinWeChat:")"#
func matches(_ line:String)->Bool{
 guard let obj=try? JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any],
 let path=obj["processImagePath"] as? String,path.hasSuffix("/NotificationCenter"),
 obj["category"] as? String=="application",let message=obj["eventMessage"] as? String else{return false}
 return ["delivered","addDelivered"].contains{message.hasPrefix("addAction: "+$0+" for "+id+":")}
}
func badgeNumber(_ s:String)->Int? {
 let digits=s.filter{$0.isNumber}
 return s.isEmpty ? 0 : Int(digits)
}
struct Badge {
 var reason="查找微信图标"
 var icon:AXUIElement?
 var previous:Int?
 var floor:Int?
 mutating func update(_ n:Int)->Bool{
 defer{previous=n}
 if let f=floor,n<=f{floor=nil}
 guard let old=previous,n>old else{return false}
 floor=min(floor ?? old,old)
 return true
 }
 mutating func read(_ w:NSRunningApplication)->Int?{
 guard let url=w.bundleURL else{reason="权限或路径";return nil}
 if icon==nil{
 guard let dock=running("com.apple.dock") else{reason="未找到程序坞";return nil}
 var diagnostic="没有匹配图标"
 func children(_ e:AXUIElement)->[AXUIElement]{
 var v:CFTypeRef?
 let result=AXUIElementCopyAttributeValue(e,"AXChildren" as CFString,&v)
 if result != .success{diagnostic=result == .apiDisabled ? "请重新授权辅助功能":"程序坞访问 "+String(result.rawValue)}
 return v as? [AXUIElement] ?? []
 }
 for l in children(AXUIElementCreateApplication(dock.processIdentifier)){
 for e in children(l){
 var v:CFTypeRef?
 if AXUIElementCopyAttributeValue(e,"AXURL" as CFString,&v) == .success,(v as? URL)?.path==url.path{icon=e;break}
 }
 if icon != nil{break}
 }
 if icon==nil{reason=diagnostic}
 }
 guard let e=icon else{return nil}
 var v:CFTypeRef?
 let err=AXUIElementCopyAttributeValue(e,"AXStatusLabel" as CFString,&v)
 if err == .noValue{return 0}
 guard err == .success,let s=v as? String else{reason="读取角标 "+String(err.rawValue);icon=nil;return nil}
 reason="非数字角标"
 return badgeNumber(s)
 }
}
class Monitor {
 var newest=mach_absolute_time()
 var nextCheck=Date.distantPast,checking=false
 func accept(_ line:String){
 guard matches(line),let d=try? JSONSerialization.jsonObject(with:Data(line.utf8)) as? [String:Any],let t=d["machTimestamp"] as? UInt64,t>newest else{return}
 newest=t;signal=true
 }
 func fallback(){
 guard !checking,Date()>=nextCheck,!stopped else{return}
 checking=true;nextCheck=Date().addingTimeInterval(4)
 DispatchQueue.global(qos:.utility).async{
 let p=Process(),io=Pipe()
 p.executableURL=URL(fileURLWithPath:"/usr/bin/log")
 p.arguments=["show","--last","12s","--style","ndjson","--predicate",predicate]
 p.standardOutput=io;p.standardError=FileHandle.nullDevice
 var data=Data()
 do{try p.run();data=io.fileHandleForReading.readDataToEndOfFile();p.waitUntilExit()}catch{}
 let lines=String(decoding:data,as:UTF8.self).components(separatedBy:"\n")
 DispatchQueue.main.async{
 self.checking=false
 for line in lines{self.accept(line)}
 }
 }
 }

 var process:Process?,pipe:Pipe?
 var signal=false,ready=false,stopped=false
 var retry=Date.distantPast,buffer=Data()
 var failure="等待通知中心"
 func start(){
 guard !stopped,process==nil,Date()>=retry else{return}
 retry=Date().addingTimeInterval(15)
 let p=Process(),io=Pipe()
 p.executableURL=URL(fileURLWithPath:"/usr/bin/log")
 p.arguments=["stream","--style","ndjson","--predicate",predicate]
 p.standardOutput=io;p.standardError=FileHandle.nullDevice
 pipe=io;process=p
 io.fileHandleForReading.readabilityHandler={ [weak self,weak p] h in
 let data=h.availableData
 if data.isEmpty{h.readabilityHandler=nil;return}
 DispatchQueue.main.async{[weak self,weak p] in
 guard let self=self,let p=p,self.process===p else{return}
 self.buffer.append(data)
 while let end=self.buffer.firstIndex(of:10){
 let line=String(decoding:self.buffer.prefix(upTo:end),as:UTF8.self)
 self.buffer.removeSubrange(...end)
 self.accept(line)
 }
 if self.buffer.count>65536{self.buffer.removeAll()}
 }}
 p.terminationHandler={ [weak self] task in
 DispatchQueue.main.async{
 guard let self=self,self.process===task else{return}
 self.failure="通知监听退出（"+String(task.terminationStatus)+"），自动重试中"
 self.clear()
 }}
 do{try p.run();ready=true}catch{failure="无法启动通知监听";clear()}
 }
 func clear(){pipe?.fileHandleForReading.readabilityHandler=nil;process=nil;pipe=nil;buffer.removeAll();ready=false;signal=false}
 func stop(){stopped=true;if let p=process,p.isRunning{p.terminate()};clear()}
 func poll()->Bool{start();fallback();defer{signal=false};return signal}
}
func fullscreen(_ pid:pid_t)->Bool{
 guard let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else{return false}
 for w in windows where w["kCGWindowOwnerPID"] as? Int32 == pid && w["kCGWindowLayer"] as? Int == 0 {
 if let bounds=w["kCGWindowBounds"] as? [String:CGFloat],let width=bounds["Width"],let height=bounds["Height"],NSScreen.screens.contains(where:{width >= $0.frame.width && height >= $0.frame.height}){return true}
 }
 return false
}
func quiet(_ start:Int,_ end:Int,_ now:Int)->Bool { start>end ? now>=start || now<end : now>=start && now<end }
if CommandLine.arguments.contains("--test"){
 let sample = #"{"processImagePath":"/test/NotificationCenter","category":"application","eventMessage":"addAction: delivered for com.tencent.xinWeChat:42"}"#
 precondition(matches(sample) && !matches(predicate) && !matches("Filtering the log data using "+predicate))
 for replacement in ["com.other.app","com.tencent.xinWeChat.test"]{precondition(!matches(sample.replacingOccurrences(of:id,with:replacement)))}
 precondition(matches(sample.replacingOccurrences(of:"delivered",with:"addDelivered")))
 for action in ["present","removeDelivered","removeDisplayed"]{precondition(!matches(sample.replacingOccurrences(of:"delivered",with:action)))}
 precondition(!matches(sample.replacingOccurrences(of:"addAction:",with:"_handleAction:")))
 precondition(!matches(sample.replacingOccurrences(of:"NotificationCenter",with:"Other")))
 precondition(quiet(1380,420,10) && !quiet(1380,420,420) && quiet(60,120,60))
 var b=Badge()
 precondition(!b.update(4) && !b.update(4) && !b.update(1))
 precondition(b.update(2) && b.update(3) && !b.update(1) && b.floor==nil)
 precondition(!b.update(0) && b.update(1) && !b.update(0) && b.floor==nil)
 precondition(badgeNumber("12")==12 && badgeNumber("")==0 && badgeNumber("•")==nil)
 print("OK");exit(0)
}
let app = NSApplication.shared
class Helper:NSObject,NSMenuDelegate,NSApplicationDelegate {
 var panel:Preferences?
 let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
 let menu=NSMenu()
 var pending=false, status="正在检查", paused=false
 var until=Date.distantPast
 var badge=Badge(),usingDock=false
 var source="正在检测"
 var preferDock:Bool{!prefs.bool(forKey:"notificationsOnly")}
 @objc func dockMode(){
 prefs.set(false,forKey:"notificationsOnly")
 if !usingDock{NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)}
 pending=false;badge=Badge();tick()
 }
 @objc func notifications(){prefs.set(true,forKey:"notificationsOnly");pending=false;tick()}
 var monitor=Monitor(),lastEvent="暂无触发记录"
 func start(){
 NotificationCenter.default.addObserver(forName:NSApplication.willTerminateNotification,object:nil,queue:.main){[weak self] _ in self?.monitor.stop()}

 item.isVisible=prefs.bool(forKey:"showIcon")
 item.button?.image=menuIcon()
 item.menu=menu;menu.delegate=self
 if !prefs.bool(forKey:"background23"){
 do {if SMAppService.mainApp.status == .notRegistered {try SMAppService.mainApp.register()};prefs.set(true,forKey:"background23")}catch {lastEvent="请在设置中检查登录启动"}
 }
 tick()
 Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){[weak self] _ in self?.tick()}
 }
 func alert(_ msg:String){let a=NSAlert();a.messageText="微信消息提醒";a.informativeText=msg;app.activate();a.runModal()}
 func menuNeedsUpdate(_ m:NSMenu){
 m.removeAllItems()
 func add(_ name:String,_ action:Selector?=nil,_ on:Bool=false){
 let i=m.addItem(withTitle:name,action:action,keyEquivalent:"");i.target=self;i.state=on ? .on:.off
 }
 add("微信消息提醒 2.3");add(status);add(lastEvent);add("设置…",#selector(settings))
 m.addItem(.separator())
 add(source)
 add("优先监测程序坞角标",#selector(dockMode),preferDock)
 add("仅监测通知中心",#selector(notifications),!preferDock)
 m.addItem(.separator())
 add("智能弹出",#selector(smart),!prefs.bool(forKey:"force"));add("强制弹出",#selector(force),prefs.bool(forKey:"force"))
 add(paused ? "恢复提醒":"暂停提醒",#selector(pause))
 add("免打扰时段…",#selector(schedule),prefs.string(forKey:"hours") != nil)
 add("登录时启动",#selector(login),SMAppService.mainApp.status == .enabled)
 m.addItem(.separator());add("测试弹出微信",#selector(showChat));add("检查运行状态",#selector(check));add("退出",#selector(quit))
 }
 @objc func quit(){monitor.stop();app.terminate(nil)}
 @objc func smart(){prefs.set(false,forKey:"force")}
 @objc func force(){prefs.set(true,forKey:"force")}
 @objc func pause(){paused.toggle();pending=false;tick()}
 @objc func login(){if SMAppService.mainApp.status == .requiresApproval{SMAppService.openSystemSettingsLoginItems();return};do{if SMAppService.mainApp.status == .enabled {try SMAppService.mainApp.unregister()}else{try SMAppService.mainApp.register()}}catch{alert(error.localizedDescription)}}
 @objc func check(){
 tick()
 let v=running(id)?.bundleURL.flatMap{Bundle(url:$0)?.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String} ?? "未运行"
 alert("微信 "+v+" · "+ProcessInfo.processInfo.operatingSystemVersionString+"\n"+status+"\n登录启动："+(SMAppService.mainApp.status == .enabled ? "已开启":"未开启")+"\n"+source+"")
 }
 func minutes(_ s:String)->[Int]?{
 let p=s.components(separatedBy:"-")
 let nums=p.compactMap{t -> Int? in
 let f=t.components(separatedBy:":")
 guard f.count==2,let h=Int(f[0]),let m=Int(f[1]),(0..<24).contains(h),(0..<60).contains(m) else{return nil}
 return h*60+m}
 return p.count==2 && nums.count==2 && nums[0] != nums[1] ? nums:nil
 }
 @objc func schedule(){
 let a=NSAlert();a.messageText="每天免打扰";a.informativeText="使用 24 小时制，例如 23:00-07:00。留空关闭。"
 let f=NSTextField(frame:NSRect(x:0,y:0,width:240,height:26));f.stringValue=prefs.string(forKey:"hours") ?? "";a.accessoryView=f;a.addButton(withTitle:"保存");a.addButton(withTitle:"取消");app.activate()
 if a.runModal() == .alertFirstButtonReturn {
 let s=f.stringValue
 if s.isEmpty{prefs.removeObject(forKey:"hours")}else if minutes(s) != nil{prefs.set(s,forKey:"hours")}else{alert("时段格式无效，原设置已保留。")}
 }}
 func visible(_ w:NSRunningApplication)->Bool {
 guard w.isActive,let list=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else{return false}
 return list.contains{ row in
 guard row["kCGWindowOwnerPID"] as? Int32 == w.processIdentifier,row["kCGWindowLayer"] as? Int == 0,let b=row["kCGWindowBounds"] as? [String:CGFloat] else{return false}
 return (b["Width"] ?? 0)>=500 && (b["Height"] ?? 0)>=350
 }
 }
 @objc func showChat(){
 guard let w=running(id),let url=w.bundleURL else{alert("请先启动微信。");return}
 w.unhide()
 let cfg=NSWorkspace.OpenConfiguration()
 cfg.activates=true
 NSWorkspace.shared.openApplication(at:url,configuration:cfg){_,err in
 DispatchQueue.main.async{
 if err != nil || !w.isActive{_=w.activate(options:[.activateAllWindows])}
 DispatchQueue.main.asyncAfter(deadline:.now()+1.2){
 self.lastEvent=(self.visible(w) ? "微信窗口已在前台 " : "未确认微信窗口可见 ")+DateFormatter.localizedString(from:Date(),dateStyle:.none,timeStyle:.medium)
 }
 }}
 }
 func tick(){
 defer{if panel?.isVisible == true{panel?.refresh()};item.button?.toolTip="微信消息提醒 · "+status+" · "+lastEvent;item.button?.title=paused ? "Ⅱ":""}
 guard let chat=running(id) else{status="微信未运行";source=status;monitor.signal=false;pending=false;badge=Badge();return}
 if !pending{badge.floor=nil}
 let changed:Bool
 if preferDock,let n=badge.read(chat){
 if !usingDock{monitor.stop();pending=false;usingDock=true}
 source="程序坞 · 微信角标 "+String(n)
 changed=badge.update(n)
 if badge.floor==nil{pending=false}
 }else{
 if usingDock{monitor=Monitor();pending=false;usingDock=false;badge=Badge()}
 source=preferDock ? badge.reason+" · 通知中心备用":"通知中心"
 changed=monitor.poll()
 guard monitor.ready || changed || pending else{status=monitor.failure;pending=false;return}
 }
 if changed{lastEvent=(usingDock ? "角标增加 ":"收到微信通知 ")+DateFormatter.localizedString(from:Date(),dateStyle:.none,timeStyle:.medium)}
 if paused{status="已暂停";pending=false;return}
 if let s=prefs.string(forKey:"hours"),let t=minutes(s){
 let c=Calendar.current
 if quiet(t[0],t[1],c.component(.hour,from:Date())*60+c.component(.minute,from:Date())){status="免打扰中";pending=false;return}}
 status="正在监听 · "+source
 if changed{pending=true;until=Date().addingTimeInterval(120)}
 guard pending,Date()<until else{pending=false;return}
 if !prefs.bool(forKey:"force"){
 status="等待停止输入或退出全屏"
 if CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown)<3{return}
 if let front=NSWorkspace.shared.frontmostApplication,fullscreen(front.processIdentifier){return}
 }
 pending=false
 lastEvent="最近自动唤起 "+DateFormatter.localizedString(from:Date(),dateStyle:.none,timeStyle:.medium)
 showChat()
 }
}
let helper=Helper()
app.setActivationPolicy(.accessory)
app.delegate=helper
app.run()
