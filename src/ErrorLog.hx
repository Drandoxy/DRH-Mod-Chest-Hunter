package mods.chest_hunter;

/**
 * Reports errors the mod recovers from to the game's log. Each place reports at most three times per
 * session, so a failure that repeats every frame cannot flood the log.
 */
class ErrorLog {
	public static var write:String->Void = null;

	static var places:Array<String> = [];
	static var counts:Array<Int> = [];

	public static function report(where:String, error:Dynamic):Void {
		var i = places.indexOf(where);
		if (i < 0) {
			places.push(where);
			counts.push(0);
			i = places.length - 1;
		}
		var count = counts[i];
		if (count >= 3)
			return;
		counts[i] = count + 1;
		// No call stack: the game cannot link the standard call-stack class.
		if (write != null)
			write(where + ": " + Std.string(error) + (count == 2 ? " (further reports of this are hidden)" : ""));
	}

	/**
	 * A plain log line. Other modules call this, never write directly: the game's bytecode loader cannot
	 * link a call through a static function variable from another module (0.1.5 failed to load).
	 */
	public static function info(text:String):Void {
		if (write != null)
			write(text);
	}

	public static function reset(?log:String->Void):Void {
		write = log;
		places = [];
		counts = [];
	}
}
