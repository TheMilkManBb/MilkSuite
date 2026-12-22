-- MemeBoard file list. The MemeBoard Media Converter replaces this file with
-- the list of your converted sounds and pictures when you save into the
-- MilkSuite\Media\MemeBoard folder.
-- (This starter copy keeps a list the old MemeBoard addon already loaded.)
if not MemeBoard_MediaManifest then
  MemeBoard_MediaManifest = { starter = true, sounds = {}, images = {} }
end
