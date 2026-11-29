Add-Type -AssemblyName System.Drawing
$outputDir = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets/arcform_cabin'))
$bitmap = New-Object Drawing.Bitmap(1800,3760)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$graphics.Clear([Drawing.Color]::FromArgb(27,29,32))
$font = New-Object Drawing.Font('Segoe UI',24,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
$views = @('_fireplace','_firebox','_interior','')
$titles = @('Fireplace','Firebox close-up','Interior toward door','Exterior 3/4')
for ($row=0; $row -lt 4; $row++) {
    for ($col=0; $col -lt 2; $col++) {
        $directory = if ($col -eq 0) {Join-Path $outputDir 'before_polish'} else {$outputDir}
        $pic = [Drawing.Image]::FromFile((Join-Path $directory ('cabin'+$views[$row]+'.png')))
        $dest = New-Object Drawing.Rectangle(($col*900),($row*940+40),900,900)
        $graphics.DrawImage($pic,$dest,0,0,900,900,[Drawing.GraphicsUnit]::Pixel)
        $pic.Dispose()
        $label = if ($col -eq 0) {'Before polish - 15,764 tris'} else {'After polish - 16,280 tris'}
        $graphics.DrawString(($label+' | '+$titles[$row]),$font,[Drawing.Brushes]::WhiteSmoke,[single]($col*900+16),[single]($row*940+5))
    }
}
$bitmap.Save((Join-Path $outputDir 'compare_polish.png'),[Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$bitmap.Dispose()
$font.Dispose()
