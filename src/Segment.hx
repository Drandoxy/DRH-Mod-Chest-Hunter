package mods.chest_hunter;

import openfl.filters.BitmapFilter;

/** One run of text in a rich line: its color and filters. (A class: the game's mod compiler rejects typedef structures.) */
class Segment {
	public var text:String;
	public var color:Int;
	public var filters:Array<BitmapFilter>;

	public function new(text:String, color:Int, filters:Array<BitmapFilter>) {
		this.text = text;
		this.color = color;
		this.filters = filters;
	}
}
