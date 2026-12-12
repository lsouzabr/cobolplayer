# COBOLify V0.5.1

Cliente Spotify para terminal Linux, escrito em GnuCOBOL, com interface verde inspirada em mainframes. Usa a Web API oficial para pesquisa e playlists, e o motor oficial Spotify Soloist para reprodução de áudio local. A interface e o cálculo do progresso continuam em COBOL. No modo remoto, controla um receptor Spotify Connect disponível (por exemplo, o Spotify no Mac do estúdio). No modo local, não exige outro aplicativo aberto após o pareamento inicial.

## Instalação e execução

```bash
sudo apt update
sudo apt install gnucobol build-essential python3 curl jq unzip
mkdir -p ~/projetos/cobolify-v051
unzip -o ~/Downloads/cobolify-v0.5.1.zip -d ~/projetos/cobolify-v051
cd ~/projetos/cobolify-v051
./start.sh
```

Adapte o caminho do ZIP à pasta de downloads. Use um terminal de pelo menos 80 colunas por 24 linhas. Configure o OAuth na seção Spotify e autenticação abaixo. `start.sh` chama `run.sh`, que compila `cobolify-v051` e carrega um token válido.

## Reprodução remota (Mac do estúdio) — modo padrão

1. Abra um receptor Spotify Connect compatível no Mac, com a mesma conta Premium. No macOS antigo, a disponibilidade do cliente precisa ser verificada. O notebook não precisa executar o Soloist nesse modo.
2. No Ubuntu, execute `./start.sh` (equivalente a `./start.sh --remote`).
3. Pressione F11 ou digite D + Enter. Escolha o número do Mac na lista. Dispositivos restritos ou sem ID não são exibidos.
4. Pressione F7, pesquise uma faixa e selecione seu número, ou pressione F6 para escolher uma playlist. O comando de reprodução é direcionado ao ID escolhido. F1 retoma a reprodução quando houver contexto disponível.

Não é necessário começar uma música manualmente no Mac se o receptor estiver disponível e aceitar os comandos. Selecionar o dispositivo não transfere automaticamente uma faixa em reprodução: inicie uma faixa ou playlist para tocar no destino. Quando outro dispositivo estiver tocando, o COBOLify apresenta o destino escolhido como IDLE em vez de mostrar a faixa do outro aparelho.

O destino remoto é memorizado em `${XDG_CONFIG_HOME:-$HOME/.config}/cobolify/playback-device.json`, fora do Git. Se o ID mudar ou o dispositivo desaparecer, abra o Spotify no Mac, use F11 e selecione-o novamente. Não há redirecionamento automático para outro dispositivo.

O Spotify Web API controla o receptor, mas não transporta áudio entre máquinas. O Mac deve manter um receptor compatível disponível. `./start.sh --local` inicia o motor Soloist no Ubuntu; `./start.sh --pair` configura somente esse motor local.

## Reprodução local: configuração do Spotify Soloist

Instale o binário oficial uma única vez. Exemplo para Ubuntu x86_64 (`uname -m`):

```bash
cd /tmp
curl -fL -o soloist.tar.gz https://soloist-builds.spotifycdn.com/soloist_release_x86_64.tar.gz
tar -xzf soloist.tar.gz
sudo install -m 755 soloist /usr/local/bin/soloist
soloist --version
```

Para outras arquiteturas consulte [Getting started](https://developer.spotify.com/personal/documentation/soloist/tutorials/getting-started). O Soloist usa PipeWire ou PulseAudio no Linux. Não redistribua o binário; baixe-o do Spotify. Se a versão expirar (código 10), atualize-a.

1. Gere uma chave em <https://developer.spotify.com/dashboard/soloist> com sua conta Premium. É diferente do Client ID e dos tokens OAuth.
2. No diretório do COBOLify, execute `./start.sh --pair`. Informe a chave quando solicitada. O script a guarda fora do Git, com permissão 600, em `~/.config/cobolify/soloist.key` (ou sob `$XDG_CONFIG_HOME`). Alternativamente, forneça `SOLOIST_API_KEY` pelo ambiente.
3. Abra o aplicativo oficial Spotify na mesma rede local e com a mesma conta. Selecione o dispositivo **COBOLify** no Spotify Connect. O modo de pareamento salva a sessão e encerra.
4. Execute `./start.sh --local`. Se solicitado, faça também o OAuth da Web API para pesquisar e listar playlists. Depois do pareamento inicial, não é necessário manter outro player aberto. Se nenhuma faixa estiver tocando, use F7 ou escolha uma playlist para iniciar.

A sessão Connect fica em `~/.config/cobolify/soloist-data` (ou sob `$XDG_CONFIG_HOME`). Preserve esse diretório. A API local do Soloist não tem autenticação: o script a vincula somente ao loopback, com porta escolhida pelo sistema. Não exponha a porta na rede. Mantenha a chave privada; o parâmetro do daemon pode ser visível a processos locais com permissões suficientes.

No modo local, a reprodução e os dados da faixa vêm de `soloist ctl`, enquanto a Web API continua fornecendo as playlists e a pesquisa. A inicialização não requer uma faixa tocando. F1 retoma a sessão existente; se ainda não houver faixa, selecione uma música ou playlist.

## Spotify e autenticação

1. Acesse <https://developer.spotify.com/dashboard> com sua conta Premium, abra/crie a aplicação COBOLify e selecione Web API.
2. Adicione a Redirect URI `http://127.0.0.1:8888/callback` e salve. Não use `localhost`.
3. Copie o Client ID. Se a conta usada no OAuth não for a proprietária, autorize-a no User Management.
4. Configure o ID:

```bash
export SPOTIFY_CLIENT_ID="SEU_CLIENT_ID_REAL"
```

Opcionalmente, mantenha uma única linha equivalente em `~/.zshrc` (Zsh) ou `~/.bashrc` (Bash). Não coloque tokens nesses arquivos.

O `run.sh` usa `spotify-auth.py --access-token`. Se necessário, o script imprime a URL de autorização no terminal. Abra-a no navegador, entre com a conta Premium correta e autorize. O callback local recebe o código OAuth e o troca por tokens com PKCE, sem Client Secret.

Os tokens existentes são reaproveitados de `~/.config/cobolify/tokens.json` se forem da mesma aplicação. O arquivo tem permissão 600. O helper renova tokens ao iniciar, quando necessário; a versão atual não renova durante a execução. Se receber 401, saia e execute `./start.sh` novamente (ou `./start.sh --local` para modo local).

Permissões: `user-read-playback-state`, `user-modify-playback-state`, `user-read-currently-playing` e `playlist-read-private`. A listagem não solicita permissões adicionais para playlists colaborativas privadas.

### Autenticação e renovação manual

```bash
python3 spotify-auth.py
python3 spotify-auth.py --refresh
SPOTIFY_ACCESS_TOKEN=$(python3 spotify-auth.py --access-token) && export SPOTIFY_ACCESS_TOKEN
```

Não imprima tokens ou compartilhe o arquivo de cache. Para trocar de conta, encerre o player, remova as variáveis antigas e mova o cache para uma cópia privada, se existir. Em seguida configure o Client ID correto e execute a autenticação em uma janela privada do navegador.

```bash
unset SPOTIFY_ACCESS_TOKEN SPOTIFY_REFRESH_TOKEN
if [ -f ~/.config/cobolify/tokens.json ]; then
  mv ~/.config/cobolify/tokens.json ~/.config/cobolify/tokens.json.bak
fi
python3 spotify-auth.py
```

## Interface e comandos

A faixa atual, o artista, o álbum, o estado e a barra de progresso aparecem acima da lista. A barra tem 40 posições e usa `progress_ms` e `duration_ms` para calcular o percentual e o tempo em COBOL. A consulta automática é feita a cada cinco segundos sem entrada, enquanto a sessão está online. O tempo da requisição de rede pode ampliar esse intervalo.

| Tecla | Alternativa + Enter | Ação |
|---|---|---|
| F1 | P | Reproduzir |
| F2 | U | Pausar |
| F3 | N | Próxima faixa |
| F4 | B | Faixa anterior |
| F5 | R | Atualizar faixa e lista |
| F6 | L | Listar playlists |
| F7 | S | Abrir pesquisa por faixa/artista |
| F8 | + | Próxima página de resultados |
| F9 | - | Página anterior |
| F10 | Q ou 0 | Sair |
| F11 | D | Listar dispositivos Spotify Connect |
| — | 1 a 6 | Selecionar dispositivo ou reproduzir faixa/playlist |

A lista inicial exibe as playlists da conta. Para tocar uma playlist, digite seu número e Enter. Para buscar uma música, pressione F7, digite o título ou artista e Enter. Escolha o número de um resultado. F6 retorna às playlists. Cada página tem até seis itens; o comando de reprodução inicia a playlist inteira ou a faixa selecionada, não abre uma lista das faixas internas da playlist. Se o destino escolhido estiver ocioso, selecione uma música ou playlist para iniciar a reprodução.

## Compilação manual

```bash
cobc -x -free -Wall spotify.cbl terminal-bridge.c -o cobolify-v051
```

Para iniciar, prefira `bash run.sh`, que também configura o token e o diretório de sessão exigido pelo programa.

## Arquivos

- `spotify.cbl`: interface SCREEN SECTION, cálculo da barra, paginação e seleção.
- `spotify-control.sh`: adaptador HTTP/JSON para biblioteca, dispositivos, reprodução remota e comandos locais via `soloist ctl`.
- `spotify-auth.py`: OAuth 2.0 PKCE, cache privado e renovação.
- `start.sh`: inicializador único, aceita `--remote`, `--local` e `--pair`.
- `run.sh`: inicialização, compilação e gerenciamento do Soloist.
- `terminal-bridge.c`: chamada ao shell sem suspender a tela do GnuCOBOL.

A V0.5.1 mantém a correção da V0.4.1 e evita limpar a tela principal em cada atualização e separa o campo de comando dos demais campos. A limpeza ocorre somente na abertura e na troca de tela de pesquisa. As requisições continuam síncronas; a interface pode aguardar a rede, mas não deve alternar para o terminal normal.

## API

- `GET /v1/me/player/devices`: dispositivos disponíveis.
- `GET /v1/me/player`: estado da reprodução remota.
- `PUT /v1/me/player/play?device_id=...`: faixa, playlist ou retomada no destino escolhido.
- `PUT /v1/me/player/pause?device_id=...`, `POST /v1/me/player/next?device_id=...` e `POST /v1/me/player/previous?device_id=...`: controles remotos.
- `soloist ctl now --json`: faixa e progresso locais.
- `GET /v1/me/playlists`: playlists paginadas.
- `GET /v1/search?type=track&limit=6&q=...`: pesquisa de músicas, com parâmetros codificados pelo curl.
- `soloist ctl play [uri]`, `pause`, `next`, `prev`, `activate`: controles locais. Veja [referência do ctl](https://developer.spotify.com/personal/documentation/soloist/reference/soloist-ctl).

Referências: [Playlists](https://developer.spotify.com/personal/documentation/web-api/reference/get-a-list-of-current-users-playlists), [Pesquisa](https://developer.spotify.com/personal/documentation/web-api/reference/search), [Reprodução](https://developer.spotify.com/personal/documentation/web-api/reference/start-a-users-playback).

## Erros

- 401 na pesquisa/playlist: token Web API expirado/inválido; reinicie ou renove manualmente. O Soloist tem sessão própria.
- Soloist indisponível: confira a instalação, a chave e o pareamento (`./start.sh --pair`).
- 403: verifique Premium do proprietário e usuário, permissões e lista de acesso.
- 404: dispositivo indisponível ou recurso inexistente. Abra o receptor no Mac e selecione-o novamente por F11/D.
- 429: respeite o intervalo de Retry-After; não insista nas requisições.
- 204 em consulta: sem dados de reprodução. Em comando de controle: sucesso sem conteúdo.

## Segurança e limites

O token não é passado na linha de comando do curl. Os termos de pesquisa são codificados como parâmetros, e as URIs são recuperadas de um cache temporário privado, sem interpolar a entrada do usuário em comandos de shell. A pasta de sessão é apagada na saída normal. Não versione tokens, arquivos de cache ou executáveis. O streaming local é realizado pelo Soloist; não há decodificador em COBOL, edição de playlists nem listagem das faixas internas de uma playlist nesta versão. Nomes longos podem ser truncados pela largura do terminal. Os scripts foram validados sintaticamente. O adaptador remoto foi testado com respostas simuladas: seleção do Mac, exclusão de dispositivos restritos, estado ocioso, progresso, pesquisa, playlist e controles direcionados. A compilação COBOL, a operação do receptor no Mac e a reprodução real ainda precisam ser validadas. O modo local foi preservado da versão anterior.

Projeto independente, sem vínculo oficial com Spotify ou IBM. Abra o Spotify em <https://open.spotify.com/>.
