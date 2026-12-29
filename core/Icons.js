// The glyph for each icon name an action can carry, one per meaning, so the
// same action looks the same in every view. Nerd Font unless noted.

var GLYPHS = {
  open: "\uf08e",                      // nf-fa-external_link
  openNew: "\uf2d2",                   // nf-fa-window_restore
  privateWindow: "\uf21b",             // nf-fa-user_secret
  switchTo: "\uf0ec",                  // nf-fa-exchange
  run: "\uf04b",                       // nf-fa-play
  menu: "\uf0c9",                      // nf-fa-reorder
  search: "\uf002",                    // nf-fa-search
  settings: "\uf013",                  // nf-fa-cog
  omarchy: "\ue900",                   // Omarchy's logo, in the "omarchy" font
  copy: "\uf0c5",                      // nf-fa-files_o
  paste: "\uf0ea",                     // nf-fa-paste
  history: "\uf1da",                   // nf-fa-history
  favoriteAdd: "\uf005",               // nf-fa-star
  favoriteRemove: "\uf006",            // nf-fa-star_o
  up: "\uf062",                        // nf-fa-arrow_up
  down: "\uf063",                      // nf-fa-arrow_down
  alias: "\uf02b",                     // nf-fa-tag
  tags: "\uf02c",                      // nf-fa-tags
  aliasRemove: "\udb84\ude20",         // nf-md-tag_off
  reset: "\uf0e2",                     // nf-fa-undo
  disable: "\uf05e",                   // nf-fa-ban
  enable: "\uf058",                    // nf-fa-check_circle
  edit: "\uf040",                      // nf-fa-pencil
  remove: "\uf1f8",                    // nf-fa-trash
  removeAll: "\udb81\udde9",           // nf-md-delete_sweep
  pin: "\udb81\udc03",                 // nf-md-pin
  unpin: "\udb81\udc04",               // nf-md-pin_off
  snippet: "\uf10d",                   // nf-fa-quote_left
  link: "\uf0c1",                      // nf-fa-link
  theme: "\uf1fc",                     // nf-fa-paintbrush
  folder: "\uf07c",                    // nf-fa-folder_open
  reveal: "\uf07b",                    // nf-fa-folder
  terminal: "\uf120",                  // nf-fa-terminal
  close: "\uf00d",                     // nf-fa-times
  closeAll: "\uf057",                  // nf-fa-times_circle
  bring: "\uf090",                     // nf-fa-sign_in
  fullscreen: "\uf065",                // nf-fa-expand
  chosen: "\uf192",                    // nf-fa-dot_circle_o
  choice: "\uf10c",                    // nf-fa-circle_o
  check: "\uf00c"                      // nf-fa-check
}

function glyph(name) { return GLYPHS[name] || "" }

if (typeof module !== "undefined") module.exports = { GLYPHS: GLYPHS, glyph: glyph }
