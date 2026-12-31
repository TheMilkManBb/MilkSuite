// MilkSuite parts for the Stream Dock: one button per MilkSuite page (GoldTrail, Journey, Finder...), in a
// group of its own in VSD Craft. It runs the main plugin's program in its "parts" role, which keeps its
// picture list in its own file (dock-want-parts.txt) so the two plugins never overwrite each other's.
process.env.MILKSUITE_DOCK_ROLE = 'parts';
require('../../com.milksuite.streamdock.milksuite.sdPlugin/plugin/index.js');
