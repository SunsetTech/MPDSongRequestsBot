unpack = unpack or table.unpack
table.unpack = unpack
table.pack = table.pack or function(...)
	local Results = {
		n = select("#", ...);
	}
	for Index = 1, Results.n do
		Results[Index] = select(Index, ...)
	end
	return Results
end

local cqueues = require"cqueues"
local dkjson = require"dkjson"
local lgi = require"lgi"
local GLib = lgi.require"GLib"

local Heartstrings = require"Moonrise.Heartstrings"
local GLibLink = require"GLibLink"
local Twinge = require"Twinge"
local Secrets = require"Secrets"

local Routines = require"MPDSongRequestsBot.Routines"
local Commands = require"MPDSongRequestsBot.Commands"

local Roses = require"Roses"
local Configuration = Roses.Configuration.Require(nil, "MPDSongRequestsBot")

local function Bind(Function, ...)
	local Arguments = {...}
	return function()
		return Function((unpack or table.unpack)(Arguments))
	end
end

local function Pump()
	GLib.MainContext.iteration(GLib.MainContext.default(), true)
end
local function StoreToken(NewToken)
	print"Storing new token"
	NewToken = dkjson.encode(NewToken)
	local Success = Secrets.Store(
		"MPDSongRequestsBot Twinge Token",
		Secrets.Schema.Application, {
			Application = "MPDSongRequestsBot";
			Purpose = "Connectivity.Twinge";
		}, nil,
		NewToken
	)
	assert(Success, "Couldn't store new token")
end


return function()
	local _ = GLib.MainLoop(GLib.MainContext.default(), false)
	local Token
	repeat
		Token = Secrets.Lookup(
			Secrets.Schema.Application, {
				Application = "MPDSongRequestsBot";
				Purpose = "Connectivity.Twinge";
			}
		)
		if not Token then 
			print"Please obtain an initial token with the ObtainToken script"
			cqueues.sleep(3)
		end
	until Token
	
	Token = dkjson.decode(Token)
	local Controller = cqueues.new()
	local Source = GLibLink.Lines.New(Controller)
	Source.base:attach()
	GLibLink.Hearts.Source.base:attach()
	Twinge.Initialize(Token, StoreToken)
	Controller:wrap(
		Bind(
			Twinge.Routines.TokenManager, 
			Token, StoreToken 
		)
	)
	local DownloadRequests = Heartstrings.Mailbox()
	local CommandGrammar = Twinge.Commands.GenerateGrammar(
		"~", Commands, {
			DownloadRequests = DownloadRequests;
		}
	)
	local OutputMailbox = Heartstrings.Mailbox()
	Controller:wrap(
		Bind(
			Twinge.Routines.Output,
			OutputMailbox
		)
	)
	Controller:wrap(
		Bind(
			Twinge.Routines.IRC,
			OutputMailbox,
			Configuration.Username, Configuration.Channel, Token,
			CommandGrammar
		)
	)
	Controller:wrap(
		Bind(Routines.QueueManager)
	)
	Controller:wrap(
		Bind(
			Routines.YoutubeDownloader,
			DownloadRequests
		)
	)
	repeat
		Pump()
	until Controller:empty()
	return true
end
