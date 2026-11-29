param([string]$Stem='cabin')
Add-Type -AssemblyName System.Drawing
$out = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets/arcform_cabin'))
$font = New-Object Drawing.Font('Segoe UI',22,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
function Draw-Panel($g,$path,$x,$y,$crop) {
    $im=[Drawing.Image]::FromFile($path)
    if ($null -eq $crop) {$crop=New-Object Drawing.Rectangle(0,0,$im.Width,$im.Height)}
    $ratio=[Math]::Min(900.0/$crop.Width,900.0/$crop.Height)
    $w=[int]($crop.Width*$ratio); $h=[int]($crop.Height*$ratio)
    $dest=New-Object Drawing.Rectangle(($x+(900-$w)/2),($y+(900-$h)/2),$w,$h)
    $g.DrawImage($im,$dest,$crop,[Drawing.GraphicsUnit]::Pixel)
    $im.Dispose()
}
$views=@('_fireplace','_firebox','_interior','','_chimney')
$titles=@('Fireplace','Firebox close-up','Interior toward door','Exterior 3/4','Chimney close-up')
if ($Stem -eq 'cabin') {
    $bmp=New-Object Drawing.Bitmap(1800,4700); $g=[Drawing.Graphics]::FromImage($bmp)
    $g.Clear([Drawing.Color]::FromArgb(27,29,32))
    for($r=0;$r -lt 5;$r++) {
        Draw-Panel $g (Join-Path $out ('before_stone/cabin'+$views[$r]+'.png')) 0 ($r*940+40) $null
        Draw-Panel $g (Join-Path $out ('cabin'+$views[$r]+'.png')) 900 ($r*940+40) $null
        $g.DrawString(('Before stone rebuild | '+$titles[$r]),$font,[Drawing.Brushes]::WhiteSmoke,16,($r*940+5))
        $g.DrawString(('After stone rebuild | '+$titles[$r]),$font,[Drawing.Brushes]::WhiteSmoke,916,($r*940+5))
    }
    $bmp.Save((Join-Path $out 'compare_stone.png'),[Drawing.Imaging.ImageFormat]::Png);$g.Dispose();$bmp.Dispose()
}
$refs=@('10_interior_outlook_cabin_jasper.jpg','04_interior_orleans_stone_fireplace.jpg','06_exterior_peavy_fieldstone_chimney.jpg')
$rv=@('_fireplace','_firebox','_chimney')
$labels=@('Jasper: packed stone, hearth and mantel','Orleans: deep opening, rubble and soot','Peavy: solid corner stones and silhouette')
$crops=@((New-Object Drawing.Rectangle(650,100,630,1120)),(New-Object Drawing.Rectangle(340,70,620,620)),(New-Object Drawing.Rectangle(350,120,520,700)))
$bmp=New-Object Drawing.Bitmap(1800,2820);$g=[Drawing.Graphics]::FromImage($bmp)
$g.Clear([Drawing.Color]::FromArgb(27,29,32))
for($r=0;$r -lt 3;$r++) {
    Draw-Panel $g (Join-Path $out ('refs/'+$refs[$r])) 0 ($r*940+40) $crops[$r]
    Draw-Panel $g (Join-Path $out ($Stem+$rv[$r]+'.png')) 900 ($r*940+40) $null
    $g.DrawString($labels[$r],$font,[Drawing.Brushes]::WhiteSmoke,16,($r*940+5))
    $g.DrawString(('Arcform | '+$Stem),$font,[Drawing.Brushes]::WhiteSmoke,916,($r*940+5))
}
$name=if($Stem -eq 'cabin'){'ref_compare.png'}else{'ref_compare_'+$Stem+'.png'}
$bmp.Save((Join-Path $out $name),[Drawing.Imaging.ImageFormat]::Png);$g.Dispose();$bmp.Dispose();$font.Dispose()
