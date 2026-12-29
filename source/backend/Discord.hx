package backend;

#if DISCORD_ALLOWED
import Sys.sleep;
import sys.thread.Thread;
import lime.app.Application;

import hxdiscord_rpc.Discord;
import hxdiscord_rpc.Types;

import flixel.util.FlxStringUtil;

import online.states.RoomState;
import online.backend.Waiter;
import online.GameClient;

class DiscordClient
{
	public static var isInitialized:Bool = false;
	private inline static final _defaultID:String = "1185697129717583982";
	public static var clientID(default, set):String = _defaultID;
	private static var presence:DiscordPresence = new DiscordPresence();
	// hides this field from scripts and reflection in general
	@:unreflective private static var __thread:Thread;

	public static function check()
	{
		if(ClientPrefs.data.discordRPC) initialize();
		else if(isInitialized) shutdown();
	}
	
	public static function prepare()
	{
		if (!isInitialized && ClientPrefs.data.discordRPC)
			initialize();

		Application.current.window.onClose.add(function() {
			if(isInitialized) shutdown();
		});
	}

	public dynamic static function shutdown()
	{
		isInitialized = false;
		Discord.Shutdown();
	}
	
	private static function onReady(request:cpp.RawConstPointer<DiscordUser>):Void
	{
		final user = cast (request[0].username, String);
		final discriminator = cast (request[0].discriminator, String);

		var message = '(Discord) Connected to User ';
		if (discriminator != '0') //Old discriminators
			message += '($user#$discriminator)';
		else //New Discord IDs/Discriminator system
			message += '($user)';

		Log.info(message);
		changePresence();
	}

	private static function onError(errorCode:Int, message:cpp.ConstCharStar):Void
	{
		Log.error('Discord: Error ($errorCode: ${cast(message, String)})');
	}

	private static function onDisconnected(errorCode:Int, message:cpp.ConstCharStar):Void
	{
		Log.info('Discord: Disconnected ($errorCode: ${cast(message, String)})');
	}

	private static function onRequest(user:cpp.RawConstPointer<DiscordUser>):Void
	{
		Discord.Respond(cast (user[0].userId, String), !GameClient.room.state.isPrivate ? DiscordActivityJoinRequestReply_Yes : DiscordActivityJoinRequestReply_No);
	}

	private static function onJoin(secret:cpp.ConstCharStar):Void
	{
		Async.runOnMain(() -> {
			GameClient.joinRoom(cast(secret, String), (err) -> {
				if (err != null) {
					Log.error('Failed to join room: $err');
					return;
				}

				Async.runOnMain(() -> {
					FlxG.switchState(() -> new RoomState());
				});
			});
		});
	}

	public static function initialize()
	{
		var discordHandlers:DiscordEventHandlers = new DiscordEventHandlers();
		discordHandlers.ready = cpp.Function.fromStaticFunction(onReady);
		discordHandlers.disconnected = cpp.Function.fromStaticFunction(onDisconnected);
		discordHandlers.errored = cpp.Function.fromStaticFunction(onError);
		discordHandlers.joinGame = cpp.Function.fromStaticFunction(onJoin);
		discordHandlers.joinRequest = cpp.Function.fromStaticFunction(onRequest);
		Discord.Initialize(clientID, cpp.RawPointer.addressOf(discordHandlers), true, null);

		if(!isInitialized) Log.info("Discord Client initialized");

		if (__thread == null)
		{
			__thread = Thread.create(() ->
			{
				while (true)
				{
					if (isInitialized)
					{
						#if DISCORD_DISABLE_IO_THREAD
						Discord.UpdateConnection();
						#end
						Discord.RunCallbacks();
					}

					// causes rpc corruption wow!!!!
					// if (haxe.Timer.stamp() - lastUpdate > 10) {
					// 	Waiter.putPersist(() -> {
					// 		updatePresence();
					// 	});
					// }

					// Wait 1 second until the next loop...
					Sys.sleep(1.0);
				}
			});
		}
		isInitialized = true;
	}

	static var state:String = null;

	public static function changePresence(details:String = 'In the Menus', ?state:String, ?smallImageKey:String, ?hasStartTimestamp:Bool, ?endTimestamp:Float, largeImageKey:String = 'icon')
	{
		var startTimestamp:Float = 0;
		if (hasStartTimestamp) startTimestamp = Date.now().getTime();
		if (endTimestamp > 0) endTimestamp = startTimestamp + endTimestamp;

		presence.state = DiscordClient.state = state;
		presence.details = details;
		presence.smallImageKey = smallImageKey;
		presence.largeImageKey = largeImageKey;
		presence.largeImageText = "Psych Online v" + Main.PSYCH_ONLINE_VERSION;
		// Obtained times are in milliseconds so they are divided so Discord can use it
		presence.startTimestamp = Std.int(startTimestamp / 1000);
		presence.endTimestamp = Std.int(endTimestamp / 1000);
		updateOnlinePresence();

		//Log.info('Discord RPC Updated. Arguments: $details, $state, $smallImageKey, $hasStartTimestamp, $endTimestamp, $largeImageKey');
	}

	public static function updateOnlinePresence():Void
	{
		if (GameClient.isConnected() && GameClient.room?.state != null)
		{
			if (!GameClient.room.state.isPrivate)
			{
				presence.partyId = GameClient.rpcClientRoomID;
				presence.joinSecret = GameClient.getRoomSecret(true);
				presence.state = "In a Public Room";
			}
			else
			{
				presence.partyId = null;
				presence.joinSecret = null;
				presence.state = "In a Private Room";
			}
			presence.partySize = GameClient.getPlayerCount();
			presence.partyMax = 6;
		}
		else
		{
			presence.partyId = null;
			presence.joinSecret = null;
			presence.partySize = 0;
			presence.partyMax = 0;
			presence.state = state;
		}
		updatePresence();
	}

	static var lastUpdate = 0.0;
	public static function updatePresence()
	{
		if (!ClientPrefs.data.discordRPC)
			return;

		Discord.UpdatePresence(cpp.RawConstPointer.addressOf(presence.__presence));
		lastUpdate = haxe.Timer.stamp();
	}
	
	inline public static function resetClientID()
	{
		clientID = _defaultID;
	}

	private static function set_clientID(newID:String)
	{
		var change:Bool = (clientID != newID);
		clientID = newID;

		if(change && isInitialized)
		{
			shutdown();
			initialize();
			updatePresence();
		}
		return newID;
	}

	#if MODS_ALLOWED
	public static function loadModRPC()
	{
		var pack:Dynamic = Mods.getPack();
		if(pack != null && pack.discordRPC != null && pack.discordRPC != clientID)
		{
			clientID = pack.discordRPC;
			//Log.info('Changing clientID! $clientID, $_defaultID');
		}
	}
	#end

	#if LUA_ALLOWED
	public static function addLuaCallbacks(lua:State)
	{
		Lua_helper.add_callback(lua, "changeDiscordPresence", changePresence);
		Lua_helper.add_callback(lua, "changeDiscordClientID", function(?newID:String) {
			if(newID == null) newID = _defaultID;
			clientID = newID;
		});
		Lua_helper.add_callback(lua, "changePresence", changePresence);
	}
	#end
}

@:allow(backend.DiscordClient)
private final class DiscordPresence
{
	public var state(get, set):String;
	public var details(get, set):String;
	public var smallImageKey(get, set):String;
	public var largeImageKey(get, set):String;
	public var largeImageText(get, set):String;
	public var startTimestamp(get, set):Int;
	public var endTimestamp(get, set):Int;

	public var partyId(get, set):String;
	public var joinSecret(get, set):String;
	public var partySize(get, set):Int;
	public var partyMax(get, set):Int;

	@:noCompletion private var __presence:DiscordRichPresence;

	function new()
	{
		__presence = new DiscordRichPresence();
	}

	public function toString():String
	{
		return FlxStringUtil.getDebugString([
			LabelValuePair.weak("state", state),
			LabelValuePair.weak("details", details),
			LabelValuePair.weak("smallImageKey", smallImageKey),
			LabelValuePair.weak("largeImageKey", largeImageKey),
			LabelValuePair.weak("largeImageText", largeImageText),
			LabelValuePair.weak("startTimestamp", startTimestamp),
			LabelValuePair.weak("endTimestamp", endTimestamp)
		]);
	}

	@:noCompletion inline function get_state():String
	{
		return __presence.state;
	}

	@:noCompletion inline function set_state(value:String):String
	{
		return __presence.state = value;
	}

	@:noCompletion inline function get_details():String
	{
		return __presence.details;
	}

	@:noCompletion inline function set_details(value:String):String
	{
		return __presence.details = value;
	}

	@:noCompletion inline function get_smallImageKey():String
	{
		return __presence.smallImageKey;
	}

	@:noCompletion inline function set_smallImageKey(value:String):String
	{
		return __presence.smallImageKey = value;
	}

	@:noCompletion inline function get_largeImageKey():String
	{
		return __presence.largeImageKey;
	}
	
	@:noCompletion inline function set_largeImageKey(value:String):String
	{
		return __presence.largeImageKey = value;
	}

	@:noCompletion inline function get_largeImageText():String
	{
		return __presence.largeImageText;
	}

	@:noCompletion inline function set_largeImageText(value:String):String
	{
		return __presence.largeImageText = value;
	}

	@:noCompletion inline function get_startTimestamp():Int
	{
		return __presence.startTimestamp;
	}

	@:noCompletion inline function set_startTimestamp(value:Int):Int
	{
		return __presence.startTimestamp = value;
	}

	@:noCompletion inline function get_endTimestamp():Int
	{
		return __presence.endTimestamp;
	}

	@:noCompletion inline function set_endTimestamp(value:Int):Int
	{
		return __presence.endTimestamp = value;
	}


	@:noCompletion inline function get_partyId():String
	{
		return cast __presence.partyId;
	}

	@:noCompletion inline function set_partyId(value:String):String
	{
		return __presence.partyId = value;
	}

	@:noCompletion inline function get_joinSecret():String
	{
		return cast __presence.joinSecret;
	}

	@:noCompletion inline function set_joinSecret(value:String):String
	{
		return __presence.joinSecret = value;
	}

	@:noCompletion inline function get_partySize():Int
	{
		return cast __presence.partySize;
	}

	@:noCompletion inline function set_partySize(value:Int):Int
	{
		return __presence.partySize = value;
	}

	@:noCompletion inline function get_partyMax():Int
	{
		return cast __presence.partySize;
	}

	@:noCompletion inline function set_partyMax(value:Int):Int
	{
		return __presence.partyMax = value;
	}
}
#end