function Resolve-UptodayLanguage {
    param(
        [string]$Preference,
        [string]$WindowsCulture = [Globalization.CultureInfo]::CurrentUICulture.Name
    )

    if ($Preference -eq 'tr') { return 'tr' }
    if ($Preference -eq 'en') { return 'en' }
    if ($WindowsCulture -match '^tr(?:-|$)') { return 'tr' }
    return 'en'
}

$script:UptodayLanguage = Resolve-UptodayLanguage

function Get-UptodayLanguage { $script:UptodayLanguage }

function Get-UptodayText([string]$Turkce, [string]$English) {
    if ($script:UptodayLanguage -eq 'en') { return $English }
    return $Turkce
}

function Read-UptodayXaml {
    param([string]$ArayuzKlasoru)

    [xml]$xaml = [IO.File]::ReadAllText((Join-Path $ArayuzKlasoru 'AnaPencere.xaml'), [Text.Encoding]::UTF8)
    $language = if ((Get-UptodayLanguage) -eq 'tr') { 'tr-TR' } else { 'en-US' }
    $xaml.DocumentElement.SetAttribute('xml:lang', $language)
    if ($language -eq 'tr-TR') { return $xaml }

    $path = Join-Path $ArayuzKlasoru 'Xaml.en.json'
    $resource = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
    $translations = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $resource.PSObject.Properties) { $translations.Add($entry.Name, [string]$entry.Value) }

    foreach ($element in $xaml.SelectNodes('//*')) {
        foreach ($attribute in $element.Attributes) {
            if ($attribute.Name -in 'Text','Content','Header','ToolTip','Title','AutomationProperties.Name','AutomationProperties.HelpText','TextBlock.Text' -or
                ($attribute.Name -eq 'Value' -and $element.LocalName -eq 'Setter' -and
                    $element.GetAttribute('Property') -in 'Text','Content','Header','ToolTip','AutomationProperties.Name','AutomationProperties.HelpText')) {
                if ($translations.ContainsKey($attribute.Value)) { $attribute.Value = $translations[$attribute.Value] }
            }
        }
        foreach ($child in $element.ChildNodes) {
            if ($child.NodeType -eq [Xml.XmlNodeType]::Text) {
                $text = $child.Value.Trim()
                if ($translations.ContainsKey($text)) { $child.Value = $child.Value.Replace($text, $translations[$text]) }
            }
        }
    }
    return $xaml
}
