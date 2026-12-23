# Backup do avatar no OBS

Backup privado dos efeitos do avatar, das artes, dos filtros e das ações do Streamer.bot. O BouncyOBS é um plugin separado. Este pacote restaura o fluxo com **Image Reaction + ShaderFilter**, usado nas reações.

## Depois de formatar

1. Instale o [OBS Studio](https://obsproject.com/), o [Image Reaction](https://github.com/scaledteam/obs-image-reaction/releases) e o [ShaderFilter](https://github.com/exeldro/obs-shaderfilter/releases). Reinicie o OBS após instalar os plugins. O ambiente de origem usava OBS 33.0.3 e ShaderFilter 2.6.1. Confira a compatibilidade dos plugins com a versão instalada.
2. Copie esta pasta inteira para um lugar permanente. Os arquivos de efeitos e as artes precisam continuar juntos.
3. No OBS, crie uma coleção de cenas nova. Em **Ferramentas → Scripts → +**, carregue `Restaurar Avatar.lua`. Informe o nome exato do microfone no OBS e clique em **Criar cena de avatar**. A cena de teste terá as duas fontes e os filtros. Se os nomes já existirem, o restaurador interrompe sem substituí-los.
4. Crie ou importe suas cenas de jogo. Com os nomes antigos das cenas, o botão **Adicionar avatar às cenas existentes** recupera as posições salvas onde a fonte ainda não existe. Confira a ordem das fontes no OBS. A coleção completa de jogos, chat e alertas fica fora deste pacote.
5. Ainda em **Ferramentas → Scripts**, adicione `Cabelo no OBS/Cabelo no OBS.lua`, `Resgate Olhos/Resgate Olhos.lua`, `Rosto meme/Rosto meme.lua` e `PetPet/PetPet.lua`. Bonk é carregado pelo script do cabelo. O script `PetPet_Test.lua` é opcional para testes. Use apenas um controlador de PetPet por vez.
6. Selecione a cena de teste e use os botões dos scripts para testar cada efeito. Teste também dois resgates juntos. O PetPet fica no topo dos filtros de reação. Se precisar, ajuste a ordem em **Filtros** na fonte do avatar.

## Streamer.bot e Twitch

1. Conecte sua conta de broadcaster à Twitch no Streamer.bot. Ative o servidor WebSocket do OBS em **Ferramentas → Configurações do servidor WebSocket** e configure a conexão em **Stream Apps → OBS** no Streamer.bot. Use a porta e a senha exibidas no seu OBS.
2. No Streamer.bot, abra **Import**, copie o conteúdo de `Streamer.bot-Reacoes.txt` e importe as cinco ações. Confira a conexão OBS nas sub-ações **OBS Studio → Raw**.
3. Em cada ação, adicione **Twitch → Channel Reward → Reward Redemption** e selecione o resgate correspondente. Recrie os resgates na Twitch se necessário. As ligações aos IDs antigos foram removidas do pacote para evitar associações incorretas.
4. Teste cada ação e depois cada resgate na Twitch. Os efeitos podem se sobrepor. Configure o cooldown global na Twitch.

| Ação | Pontos de referência | Cooldown | Duração |
| --- | --- | --- | --- |
| Ficar careca | 300 solicitados | 2 min 30 s | 60 s careca, mais saída e volta |
| Bonk | 150 no cache do Streamer.bot | conferir na Twitch | animação curta |
| Olhos saltados | 100 | 2 min | 7 min 30 s |
| Rosto meme | 200 | 6 min | 2 min |
| PetPet | 150 | 3 min | 7,2 s |

O cache local associava o cabelo a um resgate de 100 pontos. Os 300 acima seguem o valor solicitado. Confira os valores e cooldowns no painel da Twitch após conectar.

## Editar e criar

- `Shaders/` contém os quatro efeitos gráficos editáveis. O restaurador lê esses arquivos ao criar a cena. `obs-avatar.json` guarda os controles, a ordem dos filtros e os caminhos relativos das artes.
- Os PNGs usados na restauração têm tela de 757 × 624 com 64 px transparentes de cada lado. `Originais/` guarda as artes anteriores de 629 × 624 para edição. Ao exportar uma nova arte, mantenha a tela e alinhe todas as camadas.
- Para trocar imagens, selecione os arquivos nas propriedades da fonte ou dos scripts. Para editar shaders já instalados, use o ShaderFilter no OBS. Para reaplicar o backup editado, use uma coleção nova.
- Os scripts usam atalhos do OBS para disparar as ações. As recompensas ficam desligadas até serem acionadas. A duração e os controles do cabelo e do Bonk ficam no painel do script do cabelo.
- Para ajustar a velocidade do PetPet, edite `PERIOD` em `PetPet/simular.py` e execute `python PetPet/simular.py` com Pillow instalado. O script regenera `movimento.png` e mantém a duração de 7,2 s.
- `Extras/Ciclo de visibilidade.lua` é um script opcional para alternar a visibilidade de fontes.

## Verificação

Com Python instalado, execute `python -m unittest discover -s tests` nesta pasta. O teste confere arquivos, caminhos relativos e o pacote de ações. A validação visual e a conexão com a Twitch precisam ser feitas no OBS e na conta restaurados.

Este backup não contém senhas, tokens, configurações de login ou uma cópia completa do Streamer.bot. Reconecte as contas após formatar.
