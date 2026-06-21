local Heartstrings = require"Moonrise.Heartstrings"
local Stream = require"Moonrise.Stream"
local Roses = require"Roses"

---@alias MPDSongRequestsBot.Routines.YoutubeDownloader.Letter {Search: string, OnFinish: function, OnError: function}

local function Spawn(Path, Arguments)
	local stdin, stdout, stderr =
		Heartstrings.Pipe(),
		Heartstrings.Pipe(),
		Heartstrings.Pipe()
	return Heartstrings.Process(
		Path, {
			Arguments = Arguments;
			IO = {
				In = stdin;
				Out = stdout;
				Error = stderr;
			};
		}, 
		function()
		end
	), stdin, stdout, stderr
end

local function ReadLine(Source)
	local Output = ""
	local Character, Error, Events = "", nil, nil
	repeat
		Output = Output .. Character
		Character, Error, Events = Source:Read(1)
		Character = Character or ""
	until (Character == "\n") or Error or (Events and Events:find"d")
	return Output, Error, Events
end

local function Main(DownloadRequestsMailbox)
	local Sleeper = Heartstrings.Timer()
	---@type table<string, {Path: string, Title: string, Channel: string}>
	local Cache = {}
	while true do
		local Mail = DownloadRequestsMailbox:Wait()
		---@cast Mail MPDSongRequestsBot.Routines.YoutubeDownloader.Letter
		for _, Letter in ipairs(Mail) do
			print("Searching", Letter.Search)
			local Process, stdin, stdout, stderr = Spawn(
				"yt-dlp", {
					[[--default-search]], [[ytsearch]];
					[[--no-playlist]];
					[[--max-downloads]], [[1]];
					[[--get-id]];
					[[-a]], [[-]];
				}
			)
			stdin:Write(Letter.Search)
			stdin:Shutdown()
			local BufferedOut = Stream.Buffered(stdout, 1024)
			local ID = ReadLine(BufferedOut)
			stdin:Close()
			stdout:Close()
			stderr:Close()
			Process:Close()
			if ID == "" then
				print"Couldn't get video ID"
				Letter.OnError()
				return
			end
			print("Video ID:", ID)
			if Cache[ID] then
				print("Already downloaded", Cache[ID].Path)
				Letter.OnFinish(Cache[ID].Path, Cache[ID].Title, Cache[ID].Channel)
				return
			end
			Process, stdin, stdout, stderr = Spawn(
				"yt-dlp", {
						[[-x]]; 
						[[--paths]], Roses.Directory.User.Cache"MPDSongRequestsBot";
						[[-o]], [["%(title)s" - %(channel)s[%(id)s].%(ext)s]];
						[[--default-search]], [[ytsearch1]];
						[[--no-playlist]]; 
						[[--max-downloads]], [[1]]; 
						[[--audio-format]], [[opus]];
						[[--audio-quality]], [[0]];
						[[--print]], "after_move:%(filepath)s\n%(title)s\n%(channel)s";
						[[-a]], [[-]];
				}
			)
			stdin:Write(([[www.youtube.com/video/%s]]):format(Letter.Search))
			stdin:Shutdown()
			BufferedOut = Stream.Buffered(stdout, 1024)
			local Path = ReadLine(BufferedOut)
			if (Path == "") then
				stdin:Close()
				stdout:Close()
				stderr:Close()
				Process:Close()
				print"Couldn't download video"
				Letter.OnError()
				return
			end
			local Title = ReadLine(BufferedOut)
			local Channel = ReadLine(BufferedOut)
			stdin:Close()
			stdout:Close()
			stderr:Close()
			Process:Close()
			Cache[ID] = {
				Path = Path;
				Title = Title;
				Channel = Channel;
			}
			Letter.OnFinish(Path, Title, Channel)
			Sleeper:Sleep(5000)
		end
	end
end

return Main
