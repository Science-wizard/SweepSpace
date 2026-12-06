import Foundation
import SweepSpaceCore

if CommandLineInterface.wantsHelp(CommandLine.arguments) {
    print(CommandLineInterface.usage)
    exit(0)
}

if let command = CommandLineInterface.command(from: CommandLine.arguments) {
    exit(CommandLineInterface.run(command))
}

// No terminal arguments: open the app.
SweepSpaceApp.main()
