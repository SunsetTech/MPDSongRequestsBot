local Adapt = require"Moonrise.Adapt"
local DJ = require"DJ"
local Roses = require"Roses"
local Configuration = Roses.Configuration.Require(nil, "MPDSongRequestsBot")

local function Main()
	local Server = DJ.Connection()
	print"Connecting to MPD"
	local ConnectionError = Server:Connect(Configuration.MPD.Path)
	assert(ConnectionError == nil, "Couldn't connect to MPD: ".. tostring(ConnectionError))
	print(Server:ReadLine())

	---@type integer[]
	local ManagedIDs = {}
	---@type table<integer, integer>
	local ManagedPositions = {}
	if ConnectionError == nil then
		print"Connected to MPD"
		local PlaylistCommand = DJ.Command.Build"playlistinfo"
		local SubscribeCommand = DJ.Command.Build(
			"subscribe", {
				" ", DJ.Parser.Types:SubType"Command.subscribe.Name"(
					"Lua.MPDSongRequestsBot.QueueManager"
				)
			}
		)
		local GetMessagesCommand = DJ.Command.Build"readmessages"
		local IdleCommand = DJ.Command.Build(
			"idle", Adapt.Execution.Bubble.Form(
				DJ.Parser.Types:SubType"Command.idle.Argument"{
					" ","playlist";
				},
				DJ.Parser.Types:SubType"Command.idle.Argument"{
					" ","message"
				}
			)
		)
		print("Subscribing")
		Server:Invoke(SubscribeCommand)()
		while true do
			local Changed = {}
			print"Idling"
			for Response in Server:Invoke(IdleCommand) do
				local Subsystem = Response:GetElement"Subsystem"
				print(Subsystem)
				Changed[Subsystem] = true
			end
			if Changed.message then
				print"Reading messages"
				local Channel
				local Messages = {}
				for Response in Server:Invoke(GetMessagesCommand) do
					--print(Response:GetElement"Key", Response:GetElement"Value")
					local Key, Value = Response:GetElement"Key", Response:GetElement"Value"
					if Key == "channel" then
						Channel = Value
						Messages[Channel] = {}
					elseif Key == "message" then
						table.insert(Messages[Channel], Value)
					end
				end
				for _, Request in ipairs(Messages["Lua.MPDSongRequestsBot.QueueManager"]) do
					local AddCommand
					print(Request, DJ.String.Escape(Request))
					if #ManagedIDs == 0 then
						print"Adding after current song"
						AddCommand = DJ.Command.Build(
							"addid", DJ.Parser.Types:SubType"Command.addid.Arguments.At"{
								" ",([["%s"]]):format(DJ.String.Escape(Request));
								" ",([[+%u]]):format(0);
							}
						)
					else
						print"adding after last managed song"
						local LastPosition = -1
						for _, ID in ipairs(ManagedIDs) do
							local IDPosition = ManagedPositions[ID]
							LastPosition = math.max(LastPosition, IDPosition)
						end
						AddCommand = DJ.Command.Build(
							"addid", DJ.Parser.Types:SubType"Command.addid.Arguments.At"{
								" ",([["%s"]]):format(DJ.String.Escape(Request));
								" ",([[%u]]):format(LastPosition+1);
							}
						) 
					end
					for Response in Server:Invoke(AddCommand) do
						local Key, Value = Response:GetElement"Key", Response:GetElement"Value"
						if Key == "Id" then
							table.insert(ManagedIDs, tonumber(Value))
						end
					end
				end
			end
			if Changed.playlist then
				print"Playlist changed"
				---@type table<integer, integer>
				local Seen = {}
				---@type integer?
				local CurrentPosition = nil
				for Response in Server:Invoke(PlaylistCommand) do
					local Key, Value = Response:GetElement"Key", Response:GetElement"Value"
					if Key == "Pos" then
						Value = tonumber(Value)
						assert(Value,"???")
						CurrentPosition = Value
					elseif Key == "Id" then
						Value = tonumber(Value)
						assert(Value,"???")
						Seen[Value] = CurrentPosition
					end
				end
				local NewManagedIDs = {}
				for _, ID in ipairs(ManagedIDs) do
					if not Seen[ID] then
						ManagedPositions[ID] = nil
					else
						table.insert(NewManagedIDs, ID)
						ManagedPositions[ID] = Seen[ID]
					end
				end
				ManagedIDs = NewManagedIDs
			end
		end
	else
		print(ConnectionError)
	end
end

return Main
