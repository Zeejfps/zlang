Add-Type -AssemblyName System.Drawing
$outputDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets/arcform_cabin'))
$bitmap = New-Object Drawing.Bitmap(1800,2820)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$graphics.Clear([Drawing.Color]::FromArgb(27,29,32))
$font = New-Object Drawing.Font('Segoe UI',24,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
$views = @('_interior','_fireplace','')
$titles = @('Interior toward door','Fireplace from door, eye 1.6 m','Exterior 3/4')
for ($row=0; $row -lt 3; $row++) {
    for ($col=0; $col -lt 2; $col++) {
        $directory = if ($col -eq 0) {Join-Path $outputDir 'before_fireplace'} else {$outputDir}
        $pic = [Drawing.Image]::FromFile((Join-Path $directory ('cabin'+$views[$row]+'.png')))
        $dest = New-Object Drawing.Rectangle(($col*900),($row*940+40),900,900)
        $graphics.DrawImage($pic,$dest,0,0,900,900,[Drawing.GraphicsUnit]::Pixel)
        $pic.Dispose()
        $label = if ($col -eq 0) {'Before - 14,400 tris'} else {'After - 16,280 tris'}
        $graphics.DrawString(($label+' | '+$titles[$row]),$font,[Drawing.Brushes]::WhiteSmoke,[single]($col*900+16),[single]($row*940+5))
    }
}
$bitmap.Save((Join-Path $outputDir 'compare_fireplace.png'),[Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$bitmap.Dispose()
$font.Dispose()
