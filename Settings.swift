import Cocoa
import ServiceManagement

extension Helper {
 func applicationDidFinishLaunching(_ notification:Notification){
    start()
    let e=NSAppleEventManager.shared().currentAppleEvent
    let login=e?.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) || e?.paramDescriptor(forKeyword:AEKeyword(keyAELaunchedAsLogInItem)) != nil
    if !login && !CommandLine.arguments.contains("--background"){settings()}
 }
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{settings();return false}
 func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
 @objc func settings(){
    if panel == nil {panel=Preferences(self)}
    panel?.refresh()
    app.activate(ignoringOtherApps:true)
    panel?.deminiaturize(nil)
    panel?.makeKeyAndOrderFront(nil)
 }
 @objc func toggleIcon(_ b:NSButton){
    prefs.set(b.state == .on,forKey:"showIcon")
    item.isVisible=b.state == .on
 }
 @objc func mode(_ b:NSSegmentedControl){if b.selectedSegment==0{smart()}else{force()}}
 @objc func signalMode(_ b:NSSegmentedControl){if b.selectedSegment==0{dockMode()}else{notifications()}}
}
final class Preferences:NSWindow {
 unowned let helper:Helper
 let summary=NSTextField(labelWithString:"")
 let recent=NSTextField(labelWithString:"")
 let icon=NSButton(checkboxWithTitle:"显示菜单栏图标",target:nil,action:nil)
 let login=NSButton(checkboxWithTitle:"登录时启动",target:nil,action:nil)
 let pauseButton=NSButton()
 let scheduleButton=NSButton()
 let mode=NSSegmentedControl(labels:["智能弹出","强制弹出"],trackingMode:.selectOne,target:nil,action:nil)
 let signal=NSSegmentedControl(labels:["优先读取程序坞角标","仅通知中心"],trackingMode:.selectOne,target:nil,action:nil)
 init(_ h:Helper){
    helper=h
    super.init(contentRect:NSRect(x:0,y:0,width:510,height:398),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    title="微信消息提醒 · 设置";isReleasedWhenClosed=false;center()
    func place(_ v:NSView,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ height:CGFloat=26){
        v.frame=NSRect(x:x,y:y,width:w,height:height);contentView!.addSubview(v)
    }
    func label(_ s:String,_ y:CGFloat){place(NSTextField(labelWithString:s),26,y,90,20)}
    func bind(_ b:NSControl,_ action:Selector){b.target=h;b.action=action}
    let logo=NSImageView();logo.image=app.applicationIconImage;place(logo,20,315,62,62)
    summary.font = .boldSystemFont(ofSize:15);place(summary,92,346,395,22)
    recent.textColor = .secondaryLabelColor;place(recent,92,319,390,21)
    for y:CGFloat in [301,61]{let line=NSBox();line.boxType = .separator;place(line,24,y,462,1)}
    label("监测来源",261);place(signal,119,258,356,28);bind(signal,#selector(Helper.signalMode(_:)))
    label("弹出方式",218);place(mode,119,215,356,28);bind(mode,#selector(Helper.mode(_:)))
    let tip=NSTextField(labelWithString:"智能模式会等待停止输入 3 秒，并避开全屏应用。")
    tip.font = .systemFont(ofSize:12);tip.textColor = .secondaryLabelColor;place(tip,121,190,370,19)
    label("后台运行",151);place(icon,120,150,168);place(login,292,150,205)
    bind(icon,#selector(Helper.toggleIcon(_:)));bind(login,#selector(Helper.login))
    let note=NSTextField(labelWithString:"关闭窗口后继续提醒。双击应用可重新打开设置。")
    note.font = .systemFont(ofSize:12);note.textColor = .secondaryLabelColor;place(note,121,125,370,19)
    for b in [scheduleButton,pauseButton]{b.bezelStyle = .rounded;b.setButtonType(.momentaryPushIn)}
    bind(scheduleButton,#selector(Helper.schedule));bind(pauseButton,#selector(Helper.pause))
    place(scheduleButton,18,76,222,32);place(pauseButton,245,76,112,32)
    place(NSButton(title:"测试弹出",target:h,action:#selector(Helper.showChat)),364,76,128,32)
    place(NSButton(title:"退出程序",target:h,action:#selector(Helper.quit)),18,14,110,32)
    place(NSButton(title:"检查运行状态",target:h,action:#selector(Helper.check)),132,14,136,32)
    let done=NSButton(title:"完成",target:self,action:#selector(NSWindow.performClose(_:)));done.keyEquivalent="\r";place(done,382,14,110,32)
 }
 func refresh(){
    summary.stringValue=helper.status;recent.stringValue=helper.lastEvent
    mode.selectedSegment=prefs.bool(forKey:"force") ? 1:0
    signal.selectedSegment=helper.preferDock ? 0:1
    icon.state=helper.item.isVisible ? .on:.off
    let state=SMAppService.mainApp.status
    login.state=state == .enabled ? .on:.off
    login.title=state == .requiresApproval ? "登录时启动（待批准）":"登录时启动"
    pauseButton.title=helper.paused ? "恢复提醒":"暂停提醒"
    scheduleButton.title="免打扰 · "+(prefs.string(forKey:"hours") ?? "未设置")+"…"
 }
}
