import 'command.dart';
import 'commands_media.dart';
import 'commands_media_dump.dart';
import 'commands_media_fetch.dart';
import 'commands_media_owned.dart';
import 'commands_read.dart';
import 'commands_more.dart';
import 'commands_write.dart';

/// The single command registry: CLI, `schema` and MCP `tools/list` all derive
/// from this list.
final List<AgentCommand> registry = List.unmodifiable([
  initCommand(),
  refreshCommand(),
  ...readCommands(),
  ...writeCommands(),
  ...moreCommands(),
  ...mediaCommands(),
  mediaFetchCommand(),
  mediaCatalogResolveCommand(),
  ...mediaOwnedCommands(),
  ...mediaDumpCommands(),
]);
