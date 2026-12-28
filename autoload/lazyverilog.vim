" The function documented for ~/.vimrc before the rename to Cavim.
function! lazyverilog#config_set(dict) abort
  return cavim#config_set(a:dict)
endfunction
