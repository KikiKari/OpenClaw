// abstraction-provenance: {"artifact_sha256": "019f2ccdccaba8618e35ce79834f5f57480a0977bc283c3d9574bc40bae9b446", "source_sha256": "4d5b014aaca7e09477e76d0b38d42f659e0eac71c569d8cc6d825d822cb898b6", "target_language": "cpp"}
// about.html — portiert nach cpp
// Quelle: html, OpenClaw@gateway1:skills/scripting-utils/references/powershell/about.html
// auch in: OpenClaw@gateway2:skills/scripting-utils/references/powershell/about.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <map>

class HtmlElement {
public:
    std::string tag;
    std::map<std::string, std::string> attributes;
    std::vector<std::string> children;
    std::string text;

    HtmlElement(std::string t) : tag(t) {}

    void addAttribute(std::string key, std::string value) {
        attributes[key] = value;
    }

    void addChild(const HtmlElement& child) {
        children.push_back(child.render());
    }

    void addChild(const std::string& childText) {
        children.push_back(childText);
    }

    void setText(std::string t) {
        text = t;
    }

    std::string render() const {
        std::string res = "<" + tag;
        for (auto const& [key, val] : attributes) {
            res += " " + key + "=\"" + val + "\"";
        }
        if (!text.empty()) {
            res += ">" + text;
        } else {
            res += ">";
        }

        if (!children.empty()) {
            res += "\n";
            for (const auto& child : children) {
                res += "    " + child + "\n";
            }
            res += "</" + tag + ">";
        } else {
            res += "</" + tag + ">";
        }
        return res;
    }
};

class HtmlDocument {
public:
    HtmlElement html;

    HtmlDocument() : html("html") {
        html.addAttribute("class", "layout layout-holy-grail show-table-of-contents conceptual show-breadcrumb default-focus");
        html.addAttribute("lang", "en-us");
        html.addAttribute("dir", "ltr");
        html.addAttribute("data-authenticated", "false");
        html.addAttribute("data-auth-status-determined", "false");
        html.addAttribute("data-target", "docs");
        html.addAttribute("x-ms-format-detection", "none");
    }

    void generate(const std::string& filename) {
        std::ofstream file(filename);
        if (!file.is_open()) {
            throw std::runtime_error("Could not open file for writing.");
        }

        file << "<!DOCTYPE html>\n";
        file << html.render();
        file.close();
    }
};

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <output_filename.html>" << std::endl;
        return 1;
    }

    std::string filename = argv[1];

    try {
        HtmlDocument doc;

        // Head Section
        HtmlElement head("head");
        head.addChild("<title>About topics - PowerShell | Microsoft Learn</title>");
        head.addChild("<meta charset=\"utf-8\" />");
        head.addChild("<meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\" />");
        head.addChild("<meta name=\"color-scheme\" content=\"light dark\" />");
        head.addChild("<meta name=\"description\" content=\"About topics cover a range of concepts about PowerShell.\" />");
        head.addChild("<link rel=\"canonical\" href=\"https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about?view=powershell-7.6\" />");
        
        // Meta tags (simplified for structure)
        head.addChild("<meta name=\"twitter:card\" content=\"summary\" />");
        head.addChild("<meta name=\"twitter:site\" content=\"@MicrosoftLearn\" />");
        head.addChild("<meta property=\"og:type\" content=\"website\" />");
        head.addChild("<meta property=\"og:image\" content=\"https://learn.microsoft.com/media/logos/logo-powershell-social.png\" />");
        head.addChild("<meta name=\"ROBOTS\" content=\"INDEX, FOLLOW\" />");
        head.addChild("<meta name=\"apiPlatform\" content=\"powershell\" />");
        head.addChild("<meta name=\"ms.date\" content=\"2026-01-18T00:00:00Z\" />");
        head.addChild("<meta name=\"document_id\" content=\"6d07e1b4-9109-26f3-5a6a-20b41b4c66a5\" />");

        // Scripts
        head.addChild("<script id=\"msdocs-script\">var msDocs = { \"environment\": { \"accessLevel\": \"online\" }, \"data\": { \"contentLocale\": \"en-us\" } };</script>");
        head.addChild("<script src=\"/static/assets/0.4.03391.7726-67491f8e/scripts/en-us/index-docs.js\"></script>");
        
        doc.html.addChild(head);

        // Body Section
        HtmlElement body("body");
        body.addAttribute("id", "body");
        body.addAttribute("class", "layout-body ");
        body.addAttribute("lang", "en-us");
        body.addAttribute("dir", "ltr");

        // Header
        HtmlElement header("header");
        header.addAttribute("class", "layout-body-header");
        HtmlElement headerHolder("div");
        headerHolder.addAttribute("class", "header-holder has-default-focus");
        headerHolder.addChild("<a href=\"#main\" class=\"visually-hidden-until-focused\">Skip to main content</a>");
        headerHolder.addChild("<div id=\"ms--site-header\"></div>");
        header.addChild(headerHolder);
        body.addChild(header);

        // Main Content
        HtmlElement main("main");
        main.addAttribute("id", "main");
        main.addAttribute("role", "main");
        main.addAttribute("class", "layout-body-main ");

        HtmlElement contentDiv("div");
        contentDiv.addAttribute("class", "content");
        contentDiv.addChild("<h1 id=\"about-topics\">About topics</h1>");
        main.addChild(contentDiv);

        HtmlElement descriptionDiv("div");
        descriptionDiv.addAttribute("class", "content");
        descriptionDiv.addChild("<h2 id=\"description\">Description</h2>");
        descriptionDiv.addChild("<p>About topics cover a range of concepts about PowerShell.</p>");
        main.addChild(descriptionDiv);

        HtmlElement topicsDiv("div");
        topicsDiv.addAttribute("class", "content");
        topicsDiv.addChild("<h2 id=\"about-topics-1\">About Topics</h2>");
        
        // List of topics
        struct Topic { std::string id; std::string title; std::string desc; };
        std::vector<Topic> topics = {
            {"about_alias_provider", "about_Alias_Provider", "Provides access to the PowerShell aliases and the values that they represent."},
            {"about_aliases", "about_Aliases", "Describes how to use alternate names for cmdlets and commands in PowerShell."},
            {"about_ansi_terminals", "about_ANSI_Terminals", "Describes the support available for ANSI escape sequences in Windows PowerShell."},
            {"about_arithmetic_operators", "about_Arithmetic_Operators", "Describes the operators that perform arithmetic in PowerShell."},
            {"about_arrays", "about_Arrays", "Describes arrays, which are data structures designed to store collections of items."},
            {"about_assignment_operators", "about_Assignment_Operators", "Describes how to use operators to assign values to variables."},
            {"about_automatic_variables", "about_Automatic_Variables", "Describes variables that store state information for PowerShell."},
            {"about_booleans", "about_Booleans", "Describes how boolean expressions are evaluated."},
            {"about_break", "about_Break", "Describes the <code>break</code> statement."},
            {"about_built-in_functions", "about_Built-in_Functions", "Describes the built-in functions in PowerShell."},
            {"about_calculated_properties", "about_Calculated_Properties", "PowerShell provides the ability to dynamically add new properties."},
            {"about_calling_generic_methods", "about_Calling_Generic_Methods", "Generics let you tailor a method, class, structure, or interface."},
            {"about_case-sensitivity", "about_Case-Sensitivity", "PowerShell is as case-insensitive as possible while preserving case."},
            {"about_character_encoding", "about_Character_Encoding", "Describes how PowerShell uses character encoding."},
            {"about_cimsession", "about_CimSession", "Describes a <strong>CimSession</strong> object."},
            {"about_classes", "about_Classes", "Describes how you can use classes to create your own custom types."},
            {"about_classes_constructors", "about_Classes_Constructors", "Describes how to define constructors for PowerShell classes."},
            {"about_classes_inheritance", "about_Classes_Inheritance", "Describes how you can define classes that extend other types."},
            {"about_classes_methods", "about_Classes_Methods", "Describes how to define methods for PowerShell classes."},
            {"about_classes_properties", "about_Classes_Properties", "Describes how to define properties for PowerShell classes."},
            {"about_command_precedence", "about_Command_Precedence", "Describes how PowerShell determines which command to run."},
            {"about_command_syntax", "about_Command_Syntax", "Describes the syntax diagrams that are used in PowerShell."},
            {"about_comments", "about_Comments", "Describes how to use PowerShell comments."},
            {"about_comment_based_help", "about_Comment_Based_Help", "Describes how to write comment-based help topics."},
            {"about_commonparameters", "about_CommonParameters", "Describes the parameters that can be used with any cmdlet."},
            {"about_comparison_operators", "about_Comparison_Operators", "The comparison operators in PowerShell can either compare two values or filter elements."},
            {"about_continue", "about_Continue", "Describes how the <code>continue</code> statement immediately returns the program flow."},
            {"about_core_commands", "about_Core_Commands", "Lists the cmdlets that are designed for use with PowerShell providers."},
            {"about_data_files", "about_Data_Files", "PowerShell data files are used to store arbitrary data."},
            {"about_data_sections", "about_Data_Sections", "Explains Data sections, which isolate text strings."},
            {"about_debuggers", "about_Debuggers", "Describes the PowerShell debugger."},
            {"about_do", "about_Do", "Runs a statement list one or more times."},
            {"about_enum", "about_Enum", "The <code>enum</code> statement is used to declare an enumeration."},
            {"about_environment_provider", "about_Environment_Provider", "Provides access to the Windows environment variables."},
            {"about_environment_variables", "about_Environment_Variables", "Describes how to access and manage environment variables."},
            {"about_error_handling", "about_Error_Handling", "Describes the three categories of PowerShell errors."},
            {"about_execution_policies", "about_Execution_Policies", "Describes the PowerShell execution policies."},
            {"about_experimental_features", "about_Experimental_Features", "The PowerShell provides a mechanism for experimental features."},
            {"about_filesystem_provider", "about_FileSystem_Provider", "Provides access to files and directories."},
            {"about_for", "about_For", "Describes a language command you can use to run statements based on a conditional test."},
            {"about_foreach", "about_Foreach", "Describes a language command you can use to traverse all the items in a collection."},
            {"about_formatps1xml", "about_Format.ps1xml", "The <code>Format.ps1xml</code> files in PowerShell define the default display."},
            {"about_function_provider", "about_Function_Provider", "Provides access to the functions defined in PowerShell."},
            {"about_functions_advanced_methods", "about_Functions_Advanced_Methods", "Describes how functions that specify the <code>CmdletBinding</code> attribute can use methods."},
            {"about_functions_advanced_parameters", "about_Functions_Advanced_Parameters", "Explains how to add parameters to advanced functions."},
            {"about_functions_advanced", "about_Functions_Advanced", "Introduces advanced functions that are a way to create cmdlets using scripts."},
            {"about_functions_argument_completion", "about_Functions_Argument_Completion", "Argument completion is a feature of PowerShell."},
            {"about_functions_cmdletbindingattribute", "about_Functions_CmdletBindingAttribute", "Describes the attribute that makes a function work like a compiled cmdlet."},
            {"about_functions_outputtypeattribute", "about_Functions_OutputTypeAttribute", "Describes an attribute that reports the type of object that the function returns."},
            {"about_functions", "about_Functions", "Describes how to create and use functions in PowerShell."},
            {"about_group_policy_settings", "about_Group_Policy_Settings", "Describes the Group Policy settings for PowerShell."},
            {"about_hash_tables", "about_Hash_Tables", "Describes how to create, use, and sort hashtables in PowerShell."},
            {"about_hidden", "about_Hidden", "Describes the <code>hidden</code> keyword."},
            {"about_history", "about_History", "Describes how to get and run commands in the command history."},
            {"about_if", "about_If", "Describes a language command you can use to run statement lists."},
            {"about_intrinsic_members", "about_Intrinsic_Members", "Provides information about PowerShell's intrinsic members."},
            {"about_job_details", "about_Job_Details", "Provides details about background jobs."},
            {"about_jobs", "about_Jobs", "Provides information about how PowerShell background jobs run."},
            {"about_join", "about_Join", "Describes how the join operator (<code class=\"code\">-join</code>) combines multiple strings."},
            {"about_language_keywords", "about_Language_Keywords", "Describes the keywords in the PowerShell scripting language."},
            {"about_language_modes", "about_Language_Modes", "Explains language modes and their effect on PowerShell sessions."},
            {"about_line_editing", "about_Line_Editing", "Describes how to edit commands at the PowerShell command prompt."},
            {"about_locations", "about_Locations", "Describes how to access items from the working location."},
            {"about_logging_non-windows", "about_Logging_Non-Windows", "PowerShell logs internal operations from the engine."},
            {"about_logging_windows", "about_Logging_Windows", "PowerShell logs internal operations to the Windows event log."},
            {"about_logical_operators", "about_Logical_Operators", "Describes the operators that connect statements in PowerShell."},
            {"about_member-access_enumeration", "about_Member-Access_Enumeration", "Describes the automatic enumeration of list collection items."},
            {"about_methods", "about_Methods", "Describes how to use methods to perform actions on objects."},
            {"about_module_manifests", "about_Module_Manifests", "Describes the settings and practices for writing module manifest files."},
            {"about_modules", "about_Modules", "Explains how to install, import, and use PowerShell modules."},
            {"about_numeric_literals", "about_Numeric_Literals", "This article describes the syntax and usage of numeric values."},
            {"about_object_creation", "about_Object_Creation", "Explains how to create objects in PowerShell."},
            {"about_objects", "about_Objects", "Provides essential information about objects in PowerShell."},
            {"about_operator_precedence", "about_Operator_Precedence", "Lists the PowerShell operators in precedence order."},
            {"about_operators", "about_Operators", "Describes the operators that are supported by PowerShell."},
            {"about_output_streams", "about_Output_Streams", "Explains the availability and purpose of output streams."},
            {"about_packagemanagement", "about_PackageManagement", "PackageManagement is an aggregator for software package managers."},
            {"about_parameter_binding", "about_Parameter_Binding", "Parameter binding is the process that PowerShell uses to determine which parameter set is being used."},
            {"about_parameter_sets", "about_Parameter_Sets", "Describes how to define and use parameter sets in advanced functions."},
            {"about_parameters_default_values", "about_Parameters_Default_Values", "Describes how to set custom default values for cmdlet parameters."},
            {"about_parameters", "about_Parameters", "Describes how to work with command parameters in PowerShell."},
            {"about_parsing", "about_Parsing", "Describes how PowerShell parses commands."},
            {"about_path_syntax", "about_Path_Syntax", "Describes the full and relative path formats in PowerShell."},
            {"about_pipeline_chain_operators", "about_Pipeline_Chain_Operators", "Describes chaining pipelines with the <code class=\"code\">&amp;&amp;</code> and <code class=\"code\">&amp;&amp;</code> operators."},
            {"about_pipelines", "about_Pipelines", "Combining commands into pipelines in the PowerShell."},
            {"about_powershell_config", "about_PowerShell_Config", "Configuration files for PowerShell, replacing Registry configuration."},
            {"about_powershell_editions", "about_PowerShell_Editions", "Different editions of PowerShell run on different underlying runtimes."},
            {"about_preference_variables", "about_Preference_Variables", "Variables that customize the behavior of PowerShell."},
            {"about_profiles", "about_Profiles", "Describes how to create and use a PowerShell profile."},
            {"about_prompts", "about_Prompts", "Describes the <code class=\"code\">prompt</code> function."},
            {"about_properties", "about_Properties", "Describes how to use object properties in PowerShell."},
            {"about_providers", "about_Providers", "PowerShell providers provide access to data and components."},
            {"about_psconsolehostreadline", "about_PSConsoleHostReadLine", "Explains how to customize how PowerShell reads input."},
            {"about_pscustomobject", "about_PSCustomObject", "Explains the differences between the <code class=\"code\">[psobject</code> and <code class=\"code\">[pscustomobject</code> type accelerators."},
            {"about_psitem", "about_PSItem", "The automatic variable that contains the current object in the pipeline object."},
            {"about_psmodulepath", "about_PSModulePath", "This article the purpose and usage of the <code class=\"code\">$Env:PSModulePath</code> environment variable."},
            {"about_pssession_details", "about_PSSession_Details", "Provides detailed information about PowerShell sessions."},
            {"about_pssessions", "about_PSSessions", "Describes PowerShell sessions (PSSessions)."},
            {"about_pwsh", "about_Pwsh", "Explains how to use the <code class=\"code\">pwsh</code> command-line interface."},
            {"about_quoting_rules", "about_Quoting_Rules", "Describes rules for using single and double quotation marks."},
            {"about_redirection", "about_Redirection", "Explains how to redirect output from PowerShell to text files."},
            {"about_ref", "about_Ref", "Describes how to create and use a reference type variable."},
            {"about_registry_provider", "about_Registry_Provider", "Describes the features and functions of the Registry provider."},
            {"about_regular_expressions", "about_Regular_Expressions", "Describes regular expressions in PowerShell."},
            {"about_remote_disconnected_sessions", "about_Remote_Disconnected_Sessions", "Explains how to disconnect and reconnect to a PowerShell Session."},
            {"about_remote_jobs", "about_Remote_Jobs", "Describes how to run jobs on remote computers."},
            {"about_remote_output", "about_Remote_Output", "Describes how to interpret and format the output of remote commands."},
            {"about_remote_requirements", "about_Remote_Requirements", "Describes the system requirements for running remote commands."},
            {"about_remote_troubleshooting", "about_Remote_Troubleshooting", "Describes how to troubleshoot remote operations."},
            {"about_remote_variables", "about_Remote_Variables", "Explains how to use local and remote variables."},
            {"about_remote", "about_Remote", "Describes how to run remote commands in PowerShell."},
            {"about_requires", "about_Requires", "Prevents a script from running without the required elements."},
            {"about_reserved_words", "about_Reserved_Words", "Lists the reserved words that cannot be used as identifiers."},
            {"about_return", "about_Return", "Exits the current scope."},
            {"about_run_with_powershell", "about_Run_With_PowerShell", "Explains how to use the \"Run with PowerShell\" feature."},
            {"about_scopes", "about_Scopes", "Explains the concept of scope in PowerShell."},
            {"about_script_blocks", "about_Script_Blocks", "Defines what a scriptblock is."},
            {"about_script_internationalization", "about_Script_Internationalization", "Describes the script internationalization features."},
            {"about_scripts", "about_Scripts", "Describes how to run and write scripts in PowerShell."},
            {"about_session_configuration_files", "about_Session_Configuration_Files", "Describes session configuration files."},
            {"about_session_configurations", "about_Session_Configurations", "Describes session configurations."},
            {"about_signing", "about_Signing", "Explains how to sign scripts."},
            {"about_simplified_syntax", "about_Simplified_Syntax", "Describes easier, more natural-language ways of scripting."},
            {"about_special_characters", "about_Special_Characters", "Describes the special character sequences."},
            {"about_splatting", "about_Splatting", "Describes how to use splatting to pass parameters."},
            {"about_split", "about_Split", "Explains how to use the Split operator."},
            {"about_switch", "about_Switch", "Explains how to use a switch to handle multiple if statements."},
            {"about_tab_expansion", "about_Tab_Expansion", "PowerShell provides completions on input."},
            {"about_telemetry", "about_Telemetry", "Describes the telemetry collected in PowerShell."},
            {"about_thread_jobs", "about_Thread_Jobs", "Provides information about PowerShell thread-based jobs."},
            {"about_throw", "about_Throw", "Describes the <code class=\"code\">throw</code> keyword."},
            {"about_trap", "about_Trap", "Describes a keyword that handles statement-terminating errors."},
            {"about_try_catch_finally", "about_Try_Catch_Finally", "Describes how to use the <code class=\"code\">try</code>, <code class=\"code\">catch</code>, and <code class=\"code\">finally</code> blocks."},
            {"about_type_accelerators", "about_Type_Accelerators", "Describes the Type accelerators available for .NET types."},
            {"about_type_conversion", "about_Type_Conversion", "PowerShell has a flexible type system."},
            {"about_type_operators", "about_Type_Operators", "Describes the operators that work with Microsoft .NET types."},
            {"about_typesps1xml", "about_Types.ps1xml", "Explains how to use <code class=\"code\">Types.ps1xml</code> files."},
            {"about_updatable_help", "about_Updatable_Help", "Describes the updatable help system in PowerShell."},
            {"about_update_notifications", "about_Update_Notifications", "Notifies users on startup of a new version."},
            {"about_using", "about_Using", "Allows you to indicate which namespaces are used."},
            {"about_variable_provider", "about_Variable_Provider", "Variable"},
            {"about_variables", "about_Variables", "Describes how variables store values."},
            {"about_while", "about_While", "Describes a language statement that you can use to run a command block."},
            {"about_wildcards", "about_Wildcards", "Describes how to use wildcard characters in PowerShell."},
            {"about_windows_powershell_compatibility", "about_Windows_PowerShell_Compatibility", "Describes the Windows PowerShell Compatibility functionality."}
        };

        for (const auto& t : topics) {
            HtmlElement h3("h3");
            h3.addAttribute("id", t.id);
            HtmlElement a("a");
            a.addAttribute("href", t.title + "?view=powershell-7.6");
            a.addAttribute("data-linktype", "relative-path");
            a.setText(t.title);
            h3.addChild(a);
            topicsDiv.addChild(h3);

            HtmlElement p("p");
            p.setText(t.desc);
            topicsDiv.addChild(p);
        }
        main.addChild(topicsDiv);

        // Footer
        HtmlElement footer("footer");
        footer.addAttribute("id", "footer");
        footer.addAttribute("class", "footer-layout has-padding has-default-focus border-top uhf-container");
        HtmlElement footerLinks("ul");
        footerLinks.addAttribute("class", "links");
        footerLinks.addChild("<li><a href=\"#\">AI Disclaimer</a></li>");
        footerLinks.addChild("<li><a href=\"#\">Previous Versions</a></li>");
        footerLinks.addChild("<li><a href=\"#\">Blog</a></li>");
        footerLinks.addChild("<li><a href=\"#\">Contribute</a></li>");
        footerLinks.addChild("<li><a href=\"#\">Privacy</a></li>");
        footerLinks.addChild("<li><a href=\"#\">Terms of Use</a></li>");
        footerLinks.addChild("<li>&copy; Microsoft 2026</li>");
        footer.addChild(footerLinks);
        body.addChild(footer);

        doc.html.addChild(body);

        doc.generate(filename);
        std::cout << "Document generated: " << filename << std::endl;

    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
