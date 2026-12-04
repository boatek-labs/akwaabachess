(() => {
  const start = () => {
    if (typeof Chess === 'undefined') return;
    const game = new Chess();
    const board = document.getElementById('board');
    const status = document.getElementById('status');
    const history = document.getElementById('moves');
    let selected = null, targets = [], flipped = false;

    const symbols = { w:{k:'♔',q:'♕',r:'♖',b:'♗',n:'♘',p:'♙'}, b:{k:'♚',q:'♛',r:'♜',b:'♝',n:'♞',p:'♟'} };
    const squareName = (r,c) => String.fromCharCode(97+c) + (8-r);
    function render() {
      board.innerHTML = '';
      const matrix = game.board();
      for (let dr=0; dr<8; dr++) for (let dc=0; dc<8; dc++) {
        const r=flipped?7-dr:dr, c=flipped?7-dc:dc, name=squareName(r,c), piece=matrix[r][c];
        const cell=document.createElement('button');
        cell.type='button'; cell.className='square '+((r+c)%2===0?'light':'dark');
        if(selected===name) cell.classList.add('selected');
        if(targets.includes(name)) cell.classList.add(piece?'capture':'legal');
        if(piece){cell.textContent=symbols[piece.color][piece.type];cell.classList.add(piece.color==='w'?'white-piece':'black-piece');}
        cell.setAttribute('aria-label',name+(piece?' '+piece.color+' '+piece.type:' empty'));
        cell.addEventListener('click',()=>tap(name));
        board.appendChild(cell);
      }
      const moves=game.history();
      status.textContent=game.in_checkmate()?'Checkmate — '+(game.turn()==='w'?'Black':'White')+' wins':game.in_stalemate()?'Draw by stalemate':game.in_draw()?'Game drawn':game.in_check()?(game.turn()==='w'?'White':'Black')+' is in check':(game.turn()==='w'?'White':'Black')+' to move';
      history.innerHTML='';
      if(!moves.length) history.textContent='Moves will appear here.';
      for(let i=0;i<moves.length;i+=2){
        const row=document.createElement('div');row.className='move-pair';
        [String(i/2+1)+'.',moves[i],moves[i+1]||''].forEach(t=>{const span=document.createElement('span');span.textContent=t;row.appendChild(span);});
        history.appendChild(row);
      }
      document.getElementById('white-clock').textContent='White';
      document.getElementById('black-clock').textContent='Black';
    }
    function tap(square) {
      if(game.game_over()) return;
      const piece=game.get(square);
      if(selected && targets.includes(square)){
        const moving=game.get(selected);
        const promotion=moving&&moving.type==='p'&&(square.endsWith('8')||square.endsWith('1'))?'q':undefined;
        const result=game.move({from:selected,to:square,...(promotion?{promotion}:{})});
        if(result){selected=null;targets=[];render();return;}
      }
      if(piece&&piece.color===game.turn()){
        selected=square;targets=game.moves({square,verbose:true}).map(m=>m.to);
      } else {selected=null;targets=[];}
      render();
    }
    document.getElementById('new-game').addEventListener('click',()=>{game.reset();selected=null;targets=[];render();});
    document.getElementById('undo').addEventListener('click',()=>{game.undo();selected=null;targets=[];render();});
    document.getElementById('flip').addEventListener('click',()=>{flipped=!flipped;render();});
    render();
  };
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',start); else start();
})();