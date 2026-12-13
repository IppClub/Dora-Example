-- Real Dora UI, deterministic services; no model calls or user-session writes.
local D = require("Dora")
local R = require("Dev.Mobile.Remix")
local theme = require("Dev.Mobile.Theme").goTheme
local remixModel = require("Dev.Mobile.RemixModel")
local zh = D.App.locale:match("^zh") ~= nil
local function equal(actual, expected, label)
	assert(math.abs(actual-expected)<0.01, ("%s: expected %.2f, got %.2f"):format(label,expected,actual))
end
local function buttonLabel(button)
	local label
	button:eachChild(function(node)
		label = D.tolua.cast(node, "Label")
		return label ~= nil
	end)
	return assert(label, "Missing label on "..button.tag)
end
local function find(node, tag)
	if node.tag == tag then return node end
	local found
	node:eachChild(function(c) found = find(c, tag); return found ~= nil end)
	return found
end
local session = {id=91999, projectRoot=D.Content.assetPath, title="Button test", kind="main", rootSessionId=91999,
	memoryScope="main", workMode="code", status="IDLE", currentTaskStatus="IDLE", currentTaskId=92999, createdAt=1, updatedAt=1}
local sends, stops, continues, rejectStop = 0, 0, 0, true
local messages = {}
local steps = {}
local hasActivePlan = false
local lastPrompt, lastMode = "", ""
local config = {url="https://example.invalid", model="test", apiKey="test", contextWindow=64000, temperature=0, maxTokens=1000, supportsFunctionCalling=true}
local services = {
	createSession=function() return {success=true, session=session} end,
	getSession=function() return {success=true, session=session, relatedSessions={}, messages=messages, steps=steps, checkpoints={}, hasActivePlan=hasActivePlan} end,
	setWorkMode=function(_, mode) session.workMode=mode; return {success=true} end,
	sendPrompt=function(_, prompt, _, mode) sends=sends+1; lastPrompt=prompt; lastMode=mode; session.status="RUNNING"; session.currentTaskStatus="RUNNING"; return {success=true,sessionId=session.id,taskId=session.currentTaskId} end,
	continuePrompt=function() continues=continues+1; session.status="RUNNING"; session.currentTaskStatus="RUNNING"; return {success=true,sessionId=session.id,taskId=session.currentTaskId} end,
	stopSessionTask=function() stops=stops+1; return rejectStop and {success=false,message="Test rejection"} or {success=true,stopping=true} end,
	respondQuestionnaire=function() error("Unexpected questionnaire") end,
	getActiveLLMConfig=function() return {success=true,id=94999,config=config} end,
	getLLMConfig=function() return {success=true,id=94999,config=config} end,
	getLLMConfigSummaries=function() return {{id=94999,name="Test",model="test",active=true}} end,
}
D.thread(function()
	local previousSize = D.App.winSize
	local hidden = {}
	D.Director.systemUI:eachChild(function(n) if n.visible then hidden[#hidden+1]=n; n.visible=false end; return false end)
	D.App.winSize=D.Size(390,844); D.sleep(0.3)
	local host=R.startMobileRemix({entry={id="primary-action-test", title="按钮切换验证", workDir=D.Content.assetPath, fileName=D.Path(D.Content.assetPath,"Script","init")}, services=services, onBack=function() end, onPlay=function() end})
	local ok, err = xpcall(function()
		local function checkSpacing(button)
			local input=assert(find(host,"remix-input"))
			local plan=assert(find(host,"remix-mode-plan"))
			local code=assert(find(host,"remix-mode-code"))
			-- Each mode now has a segmented label, with exactly one brand-colored selection.
			local planLabel,codeLabel=buttonLabel(plan),buttonLabel(code)
			assert(planLabel.text==(zh and "计划" or "Plan") and codeLabel.text==(zh and "执行" or "Code"),"Wrong mode labels")
			local brand,muted=theme.brand%0x1000000,theme.muted%0x1000000
			assert(brand~=muted and (session.workMode=="plan" or session.workMode=="code"))
			assert(planLabel.color3:toRGB()==(session.workMode=="plan" and brand or muted),"Plan selection mismatch")
			assert(codeLabel.color3:toRGB()==(session.workMode=="code" and brand or muted),"Code selection mismatch")
			local safe=D.App.safeArea
			local left,right,bottom,top=safe.x,safe.x+safe.width,safe.y,safe.y+safe.height
			local model=assert(find(host,"remix-model-config"))
			equal(input.x,left+28,"Input left inset")
			equal(input.x+input.width,right-28,"Input right inset")
			equal(input.y,bottom+60,"Input bottom inset")
			equal(input.height,54,"Composer input height")
			equal(button.width,32,"Primary action width")
			equal(button.height,32,"Primary action height")
			equal(button.y,bottom+24,"Action bottom inset")
			equal(button.x+button.width,input.x+input.width,"Input/action right alignment")
			equal(input.y-button.y-button.height,4,"Input/action row gap")
			equal(code.x,left+26,"Mode row left edge")
			equal(code.width,safe.width<360 and 36 or 46,"Segment width")
			equal(plan.width,code.width,"Mode widths differ")
			equal(code.height,26,"Segment height")
			equal(plan.height,code.height,"Mode heights differ")
			equal(plan.x-code.x-code.width,2,"Mode segment gap")
			equal(model.x-plan.x-plan.width,8,"Mode/model gap")
			equal(model.height,30,"Model selector height")
			for _,item in ipairs({code,plan,model}) do
				equal(item.y+item.height/2,button.y+button.height/2,"Toolbar vertical alignment")
			end
			assert(model.width>0 and model.x+model.width<=button.x-8,"Model selector overlaps action")
			local back=assert(find(host,"remix-back"))
			local play=assert(find(host,"remix-play"))
			local statusText=assert(find(host,"remix-status-text"))
			local header=assert(statusText.parent)
			assert(header==assert(find(host,"remix-title")).parent,"Title and status must share a clip")
			equal(header.height,44,"Header height")
			equal(header.y,top-64,"Header top inset")
			equal(header.y,back.y,"Header/back alignment")
			equal(header.x,back.x+back.width+8,"Back/title gap")
			equal(header.width,math.max(40,safe.width-184),"Title clip width")
			equal(statusText.y,10,"Header status baseline")
			equal(play.x+play.width,right-22,"Play right edge")
			equal(play.y,back.y+8,"Play header alignment")
			equal(play.width,70,"Play width")
			equal(play.height,32,"Play height")
			assert(play.x>=header.x+header.width and buttonLabel(play).text=="GO!","Play overlaps the title or has wrong label")
			local idle=button.tag=="remix-send"
			assert(play.touchEnabled==idle,"Play availability during an active task")
			assert(code.touchEnabled==idle and plan.touchEnabled==idle,"Mode availability during an active task")
			local transcript=assert(find(host,"remix-transcript"))
			local errorLabel=find(host,"remix-error")
			local composerTop=input.y+input.height+12
			if errorLabel then equal(errorLabel.y,composerTop+12,"Error gap") end
			equal(transcript.y,(errorLabel and errorLabel.y+errorLabel.height or composerTop)+12,"Transcript bottom gap")
			equal(transcript.x,left+22,"Transcript left inset")
			equal(transcript.width,safe.width-44,"Transcript width")
			local tools=assert(find(host,"remix-tool-files")).parent
			equal(tools.y,back.y-34,"Header/tools gap")
			equal(tools.y-transcript.y-transcript.height,14,"Tools/transcript gap")
			assert(transcript.height>40,"Insufficient transcript space")
			local welcome=find(host,"remix-welcome")
			if #messages==0 and #steps==0 then
				assert(welcome,"Empty transcript missing welcome")
				equal(welcome.x,left+safe.width/2,"Welcome horizontal balance")
				equal(welcome.y,transcript.y+transcript.height/2,"Welcome vertical balance")
			else
				assert(not welcome,"Welcome overlaps the transcript")
			end
			local scroll=assert(find(host,"remix-scroll"))
			equal(scroll.y-scroll.area.height/2,0,"Transcript has hidden footer spacing")
			assert(input.width>0,"Non-positive input width")
		end
		local function resize(size)
			D.App.winSize=size
			for i=1,30 do
				D.sleep(0.02)
				if D.App.winSize.width==size.width and D.App.winSize.height==size.height
					and math.abs(find(host,"remix-input").width-D.App.safeArea.width+56)<0.01 then return end
			end
			error(("Resize to %dx%d failed, got %dx%d"):format(size.width,size.height,D.App.winSize.width,D.App.winSize.height))
		end
		local function action(mode)
			assert(not find(host, mode=="send" and "remix-stop" or "remix-send"), "Send and Stop visible together")
			local button=assert(find(host,"remix-"..mode),"Missing "..mode)
			checkSpacing(button)
			return button
		end
		find(host,"remix-mode-plan"):emit("Tapped")
		assert(session.workMode=="plan")
		action("send")
		find(host,"remix-mode-code"):emit("Tapped")
		assert(session.workMode=="code")
		local send=action("send")
		local x,y,w,h=send.x,send.y,send.width,send.height
		local input=assert(find(host,"remix-input"))
		input:emit("TextInput","调整游戏")
		input:emit("TextEditing","ni")
		send:emit("Tapped"); assert(sends==0,"Sent unfinished IME composition")
		input:emit("TextEditing","")
		D.sleep(0.05); D.App:saveScreenshot("/tmp/dora-remix-primary-send"); D.sleep(0.08)
		send:emit("Tapped"); assert(sends==1)
		local regularStatusY=assert(find(host,"remix-status-text")).y
		local function checkWorking(message)
			local label=assert(find(host,"remix-status-text"))
			assert(label.text==(zh and "Dora 正在创作…" or "Dora is working…"),message)
			assert(not find(host,"remix-thinking-preview").visible and not find(host,"remix-thinking-fade").visible,message)
		end
		checkWorking("Premature thinking preview")
		steps={{id=93001,taskId=session.currentTaskId,step=1,tool="message",status="RUNNING",reason="",reasoningContent="先分析界面\n核对状态栏最后一行\n"}}
		D.sleep(0.35)
		local thinkingStatus=assert(find(host,"remix-status-text"),"Thinking status label missing")
		local thinkingText=assert(find(host,"remix-thinking-preview"),"Thinking detail label missing")
		local fade=assert(find(host,"remix-thinking-fade"))
		assert(not find(host,"remix-welcome"),"Welcome mascot remained over active transcript")
		assert(thinkingText.visible and fade.visible and thinkingText.parent==thinkingStatus.parent,"Missing inline thinking preview")
		equal(thinkingText.x,thinkingStatus.width+8,"Thinking title/preview gap")
		equal(thinkingText.y,thinkingStatus.y,"Thinking preview baseline")
		equal(fade.x,thinkingText.x,"Thinking fade alignment")
		assert(thinkingStatus.text==(zh and "正在思考" or "Thinking"),"Thinking status title mismatch: "..tostring(thinkingStatus.text))
		assert(thinkingStatus.y==regularStatusY,"Thinking status title moved vertically")
		assert(thinkingStatus.color3:toRGB()==theme.muted%0x1000000,"Thinking status title is not muted")
		assert(remixModel.resolveRemixThinkingStatus(steps,session.currentTaskId)=="核对状态栏最后一行","Wrong last reasoning line")
		assert(thinkingText.text=="先分析界面 核对状态栏最后一行","Inline thinking preview did not flatten lines: "..tostring(thinkingText.text))
		assert(thinkingText.textWidth==-1,"Thinking detail wrapped instead of staying on one line")
		assert(thinkingText.color3:toRGB()==theme.muted%0x1000000,"Thinking detail is not muted gray")
		steps[1].reasoningContent="先分析界面\n这是一段用于验证中英文 mixed content 在有限宽度内能够按照真实字形宽度安全截断而不是直接被裁掉的很长思考文本"
		D.sleep(0.35)
		local ellipsizedThinking=assert(find(host,"remix-thinking-preview"))
		assert(string.match(ellipsizedThinking.text,"^….*思考文本$")~=nil,"Overflowing thinking detail has no ellipsis: "..tostring(ellipsizedThinking.text))
		assert(ellipsizedThinking.x+ellipsizedThinking.width<=ellipsizedThinking.parent.width,"Thinking text exceeds header clip")
		D.App:saveScreenshot("/tmp/dora-remix-thinking"); D.sleep(0.08)
		steps[1].reason="开始输出正文"
		D.sleep(0.35)
		checkWorking("Content output did not restore Remix status")
		steps={steps[1],{id=93002,taskId=session.currentTaskId,step=2,tool="message",status="RUNNING",reason="",reasoningContent=""}}
		D.sleep(0.35)
		checkWorking("Next loop reused stale reasoning status")
		local stop=action("stop")
		assert(stop.x==x and stop.y==y and stop.width==w and stop.height==h,"Action slot moved")
		assert(find(host,"remix-input")==input,"Send/Stop transition replaced IME node")
		D.sleep(0.05); D.App:saveScreenshot("/tmp/dora-remix-primary-stop"); D.sleep(0.08)
		input:emit("TextInput","下一轮草稿"); input:emit("TextEditing","ni")
		host.visible=false; stop:emit("Tapped"); assert(stops==0,"Hidden stop acted"); host.visible=true
		stop:emit("Tapped"); assert(stops==1 and action("stop").touchEnabled,"Rejected stop did not remain retryable")
		rejectStop=false; action("stop"):emit("Tapped")
		assert(stops==2 and not action("stop").touchEnabled,"Stop request not disabled")
		action("stop"):emit("Tapped"); assert(stops==2,"Duplicate stop request")
		assert(find(host,"remix-input")==input and find(host,"remix-input-text").text=="下一轮草稿ni","Stop lost draft/composition")
		session.currentTaskFinalizing=true; session.status="DONE"; session.currentTaskStatus="DONE"; D.sleep(0.35)
		local finishing=action("stop"); assert(not finishing.touchEnabled,"Finalizing stop enabled")
		finishing:emit("Tapped"); assert(stops==2)
		session.currentTaskFinalizing=false; D.sleep(0.35)
		assert(action("send").touchEnabled,"Send did not return after finalization")
		finishing:emit("Tapped"); assert(stops==2 and sends==1,"Stale Stop acted or sent draft")
		for _,state in ipairs({"FAILED","STOPPED","DONE"}) do
			session.status=state; session.currentTaskStatus=state; D.sleep(0.3); assert(action("send").touchEnabled)
		end
		session.status="IDLE"; session.currentTaskStatus="RUNNING"; D.sleep(0.3)
		assert(action("stop").touchEnabled,"Active task with stale session status lost Stop")
		session.status="WAITING_USER"; session.currentTaskStatus="WAITING_USER"; D.sleep(0.3)
		assert(action("stop").touchEnabled,"Waiting session lost Stop")
		for _,size in ipairs({D.Size(320,568),D.Size(391,844),D.Size(768,1024),D.Size(844,390)}) do
			resize(size); action("stop")
			D.App:saveScreenshot("/tmp/dora-remix-spacing-"..size.width);D.sleep(0.1)
		end
		session.status="DONE"; session.currentTaskStatus="DONE"; D.sleep(0.35)
		for _,size in ipairs({D.Size(390,844),D.Size(844,390)}) do
			resize(size); action("send")
			D.App:saveScreenshot("/tmp/dora-remix-play-"..size.width);D.sleep(0.1)
		end
		-- Check both empty and populated landscape views after the task completes.
		steps={}
		D.sleep(0.35); action("send")
		messages[1]={id=93999,taskId=session.currentTaskId,role="user",content="保留横屏对话空间"}
		messages[2]={id=94000,taskId=session.currentTaskId,role="assistant",content="已完成当前处理。"}
		D.sleep(0.35); action("send")
		assert(find(host,"message-93999") and find(host,"message-94000"),"Landscape transcript messages missing")
		resize(D.Size(390,844)); action("send")
		session.status="STOPPED"; session.currentTaskStatus="STOPPED"; D.sleep(0.35)
		local continue=assert(find(host,"remix-action-continue"),"Interrupted session has no Continue action")
		continue:emit("Tapped"); assert(continues==1 and session.currentTaskStatus=="RUNNING","Continue action did not resume the task")
		D.sleep(0.35); assert(not find(host,"remix-action-continue"),"Continue action remained while task was active")
		session.status="DONE"; session.currentTaskStatus="DONE"; session.workMode="plan"; hasActivePlan=true; D.sleep(0.35)
		local develop=assert(find(host,"remix-action-start-development"),"Completed plan has no Start Development action")
		local sendsBefore=sends
		develop:emit("Tapped")
		assert(sends==sendsBefore+1 and session.workMode=="code" and lastMode=="code","Start Development did not enter Code mode and send")
		assert(string.find(lastPrompt,".agent/plan/PLAN.md",1,true) and string.find(lastPrompt,"PROGRESS.md",1,true),"Start Development prompt does not match Web IDE plan handoff")
	end, debug.traceback)
	host:removeFromParent(true); D.App.winSize=previousSize
	for _,n in ipairs(hidden) do n.visible=true end
	D.Content:save("/tmp/dora-remix-primary-action.result",ok and "passed exclusiveSlot=1 fixedGeometry=1 sendStopSend=1 stoppingFinalizing=1 retry=1 staleClick=1 hidden=1 draftIME=1 terminalStates=1 taskStatusFallback=1 uniformSpacing=1 alignedEdges=1 fourViewportSizes=1 playInHeader=1 segmentedMode=1 thinkingTail=1 continueAction=1 startDevelopment=1 noLLM=1\n" or "failed: "..tostring(err))
end)
