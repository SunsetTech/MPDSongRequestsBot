local posix = require"posix"
local Adapt = require"Moonrise.Adapt"
local AST = require"Moonrise.AST"
local Transform = Adapt.Transform
local Chatter = require"Chatter"
local DJ = require"DJ"
local Roses = require"Roses"
local Configuration = Roses.Configuration.Require(nil, "MPDSongRequestsBot")

local Commands; Commands = {
	{
		Name = "current";
		Execute = function(OutputMailbox, Connection, Event)
			local Server = DJ.Connection()
			Server:Connect(Configuration.MPD.Path)
			Server:ReadLine()
			local currentsongCommand = DJ.Command.Build"currentsong"
			local Info = {}
			for Response in Server:Invoke(currentsongCommand) do
				Info[Response:GetElement"Key"] = Response:GetElement"Value"
			end
			OutputMailbox:Send{
				Connection = Connection;
				Message = Chatter.Command.PRIVMSG(
					Event.Params[1], 
					Info.Title and Configuration.Format.Song(Info.Artist or "?", Info.Album or "?", Info.Date or "?", Info.Title or "?")
					or Configuration.Format.File(posix.basename(Info.file):gsub("%[[^]]+]%.opus$",""))
				);
			}
		end;
	};
	{
		Name = "request";
		Execute = function(OutputMailbox, Connection, Event, Arguments, Context)
			assert(Arguments)
			Context.DownloadRequests:Send{
				Search = Arguments;
				OnFinish = function(Path, Title, Channel)
					OutputMailbox:Send{
						Connection = Connection;
						Message = Chatter.Command.PRIVMSG(
							Event.Params[1], ([[Adding "%s" - %s to queue]]):format(Title, Channel)
						);
					}
					local Server = DJ.Connection()
					Server:Connect"/var/run/mpd/socket"
					Server:ReadLine()
					local SendMessageCommand = DJ.Command.Build(
						"sendmessage", {
							" ", DJ.Parser.Types:SubType"Command.subscribe.Name"(
								"Lua.MPDSongRequestsBot.QueueManager"
							);
							" ", ([["%s"]]):format(DJ.String.Escape(Path))
						}
					)
					Server:Invoke(SendMessageCommand)()
				end;
				OnError = function()
					OutputMailbox:Send{
						Connection = Connection;
						Message = Chatter.Command.PRIVMSG(
							Event.Params[1], ([[Couldn't find/download anything for "%s"]]):format(Arguments)
						);
					}
				end;
			}
			OutputMailbox:Send{
				Connection = Connection;
				Message = Chatter.Command.PRIVMSG(
					Event.Params[1], ([[Searching for: %s]]):format(Arguments)
				);
			}
		end;
		
		Arguments = Transform.Atleast(1, Transform.Bytes(1)) / AST.Lenses.Flat;
	};
}; return Commands;
