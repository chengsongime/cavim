" A list of files for the simulator (*.f).
setlocal commentstring=//\ %s comments=:// formatoptions-=t textwidth=0
let b:undo_ftplugin = (exists('b:undo_ftplugin') ? b:undo_ftplugin . ' | ' : '') . 'setlocal commentstring< comments< formatoptions< textwidth<'
