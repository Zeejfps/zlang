Add-Type -AssemblyName System.Drawing
$assetDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets'))
$outputDir = Join-Path $assetDir 'arcform_cabin'
$font = New-Object Drawing.Font('Segoe UI', 26, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
$brush = [Drawing.Brushes]::WhiteSmoke
function Save-Comparison([bool]$wire) {
    $bitmap = New-Object Drawing.Bitmap(1800, 2820)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([Drawing.Color]::FromArgb(27,29,32))
    $views = @('', '_door', '_interior')
    for ($row=0; $row -lt 3; $row++) {
        for ($col=0; $col -lt 2; $col++) {
            if ($wire) {
                $stem = if ($col -eq 0) {'old_cabin_wire'} else {'cabin_wire'}
                $path = Join-Path $outputDir ($stem+$views[$row]+'.png')
            } else {
                $directory = if ($col -eq 0) {$assetDir} else {$outputDir}
                $path = Join-Path $directory ('cabin'+$views[$row]+'.png')
            }
            $pic = [Drawing.Image]::FromFile($path)
            $dest = New-Object Drawing.Rectangle(($col*900),($row*940+40),900,900)
            $graphics.DrawImage($pic,$dest,0,0,900,900,[Drawing.GraphicsUnit]::Pixel)
            $pic.Dispose()
            $label = if ($col -eq 0) {'Old cabin - 11,836 triangles'} else {'Arcform cabin - 16,280 triangles'}
            $view = if ($row -eq 0) {'3/4'} else {$views[$row].Substring(1)}
            $graphics.DrawString(($label+' | '+$view),$font,$brush,[single]($col*900+18),[single]($row*940+3))
        }
    }
    $name = if ($wire) {'compare_wire.png'} else {'compare.png'}
    $bitmap.Save((Join-Path $outputDir $name),[Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
}
Save-Comparison $false
Save-Comparison $true
$stages = @('01_blockout','02_primary','03_secondary','04_detail','05_surface','06_qa')
$bitmap = New-Object Drawing.Bitmap(1000,2940)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$graphics.Clear([Drawing.Color]::FromArgb(27,29,32))
for ($row=0; $row -lt 6; $row++) {
    $graphics.DrawString($stages[$row],$font,$brush,[single]16,[single]($row*490+3))
    for ($col=0; $col -lt 2; $col++) {
        $view = if ($col -eq 0) {'front'} else {'interior'}
        $pic = [Drawing.Image]::FromFile((Join-Path $outputDir ('stages/'+$stages[$row]+'_'+$view+'.png')))
        $dest = New-Object Drawing.Rectangle(($col*500),($row*490+40),500,450)
        $graphics.DrawImage($pic,$dest,0,0,1000,900,[Drawing.GraphicsUnit]::Pixel)
        $pic.Dispose()
    }
}
$bitmap.Save((Join-Path $outputDir 'stage_progression.png'),[Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose(); $bitmap.Dispose(); $font.Dispose()
